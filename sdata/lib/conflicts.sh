# Conflict detection for iNiR
# Checks for packages that might conflict with Quickshell's functionality

check_conflicts() {
    echo -e "${STY_CYAN}Checking for conflicting packages...${STY_RST}"

    local conflicts=()
    local conflict_services=()
    local other_shells=()
    local package_manager=""
    local result kind value pkg c svc
    result=$(inir_native_cli install-conflicts) || return 1
    while IFS=$'\t' read -r kind value; do
        case "$kind" in
            manager) package_manager="$value" ;;
            shell) other_shells+=("$value") ;;
            conflict) conflicts+=("$value") ;;
            service) conflict_services+=("$value") ;;
            *) return 1 ;;
        esac
    done <<< "$result"

    if [ ${#other_shells[@]} -gt 0 ]; then
        echo -e "${STY_YELLOW}Other shells installed:${STY_RST} ${other_shells[*]}"
        echo -e "${STY_BOLD}They can stay:${STY_RST} iNiR runs on its own runtime and config, and starts only"
        echo -e "in the compositors you set it up on. Just don't start both shells in the same session."
        echo ""
        # INIR_REMOVE_OTHER_SHELLS carries the pick from the inir install wizard; asked here otherwise, and -y keeps them.
        local remove_shells="${INIR_REMOVE_OTHER_SHELLS:-}"
        if [[ -z "$remove_shells" ]] && [[ "$package_manager" == "pacman" || "$package_manager" == "xbps" ]]; then
            tui_confirm "Remove ${other_shells[*]}? (not needed for iNiR)" "no" && remove_shells=yes
        fi
        if [[ "$remove_shells" == yes ]]; then
            # Meta-packages first, then shells, then runtimes.
            local ordered_remove=()
            for pkg in cachyos-niri-noctalia noctalia-shell noctalia-qs noctalia-qs-git \
                       dms-shell dms-shell-git caelestia-shell caelestia-shell-git bms-shell-bin; do
                [[ " ${other_shells[*]} " == *" $pkg "* ]] && ordered_remove+=("$pkg")
            done
            _remove_other_shells "${ordered_remove[@]}"
        else
            # The distro's deps step keeps a Quickshell fork they bring instead of swapping it.
            INIR_KEPT_SHELLS="${other_shells[*]}"
            export INIR_KEPT_SHELLS
        fi
        echo ""
    fi

    if [ ${#conflicts[@]} -gt 0 ]; then
        echo -e "${STY_YELLOW}Found potential conflicting packages:${STY_RST}"
        for c in "${conflicts[@]}"; do
            echo -e "  ${STY_RED}!${STY_RST} $c"
        done
        echo ""

        echo -e "${STY_BOLD}iNiR provides its own bar, notifications, wallpaper, and shell.${STY_RST}"
        echo -e "Running other shells/bars simultaneously causes visual glitches or double notifications."
        echo ""

        # Offer to disable non-critical conflicting services
        if [ ${#conflict_services[@]} -gt 0 ]; then
            echo -e "${STY_CYAN}Detected running services:${STY_RST}"
            for svc in "${conflict_services[@]}"; do
                if systemctl --user is-active "$svc" &>/dev/null; then
                    echo -e "  ${STY_YELLOW}*${STY_RST} $svc (active)"
                elif systemctl --user is-enabled "$svc" &>/dev/null; then
                    echo -e "  ${STY_FAINT}o${STY_RST} $svc (enabled)"
                fi
            done
            echo ""

            if [[ "$ask" == "true" ]]; then
                if tui_confirm "Disable conflicting services automatically?"; then
                    echo ""
                    for svc in "${conflict_services[@]}"; do
                        if systemctl --user is-enabled "$svc" &>/dev/null 2>&1 || systemctl --user is-active "$svc" &>/dev/null 2>&1; then
                            echo -e "${STY_CYAN}Disabling $svc...${STY_RST}"
                            _disable_conflict "$svc" && \
                                log_success "Disabled $svc" || \
                                log_warning "Could not disable $svc (may need manual intervention)"
                        fi
                    done
                    echo ""
                    log_success "Conflicting services disabled"
                else
                    echo -e "${STY_YELLOW}You can disable them later with:${STY_RST}"
                    echo -e "  ${STY_FAINT}systemctl --user disable --now <service>${STY_RST}"
                fi
            else
                # Non-interactive (-y): auto-disable conflicting services
                echo -e "${STY_CYAN}Non-interactive mode: Auto-disabling conflicting services...${STY_RST}"
                for svc in "${conflict_services[@]}"; do
                    if systemctl --user is-enabled "$svc" &>/dev/null 2>&1 || systemctl --user is-active "$svc" &>/dev/null 2>&1; then
                        _disable_conflict "$svc" && \
                            log_success "Disabled $svc" || \
                            log_warning "Could not disable $svc"
                    fi
                done
            fi
        else
            echo -e "${STY_YELLOW}Recommendation: Uninstall or disable them manually.${STY_RST}"
        fi

        echo ""
        if [[ "$ask" == "true" ]]; then
            read -p "Press Enter to continue installation (or Ctrl+C to abort)..."
        else
            echo "Continuing in non-interactive mode..."
        fi
    elif [ ${#other_shells[@]} -eq 0 ]; then
        log_success "No conflicting packages found."
    fi
}

# Remove other shells the person chose to remove (pacman, xbps).
# Uses -Rdd to skip dependency checks: a shell's meta-package, the shell and its runtime go together.
_remove_other_shells() {
    local pkg
    for pkg in "$@"; do
        case "$package_manager" in
            pacman)
                pacman -Qi "$pkg" &>/dev/null 2>&1 || continue
                ;;
            xbps)
                xbps-query -p pkgver "$pkg" &>/dev/null 2>&1 || continue
                ;;
            *)
                continue
                ;;
        esac

        # Stop related services before removal
        local svc_name="${pkg}.service"
        if declare -F has_usable_systemd_user_manager >/dev/null 2>&1 \
                && has_usable_systemd_user_manager; then
            systemctl --user stop "$svc_name" 2>/dev/null || true
            systemctl --user disable "$svc_name" 2>/dev/null || true
        fi

        log_info "Removing $pkg..."
        case "$package_manager" in
            pacman)
                pkg_sudo pacman -Rdd --noconfirm "$pkg" 2>/dev/null \
                    || pkg_sudo pacman -R --noconfirm "$pkg" 2>/dev/null \
                    || log_warning "Could not remove $pkg — install may fail"
                ;;
            xbps)
                pkg_sudo xbps-remove -R -- "$pkg" 2>/dev/null \
                    || log_warning "Could not remove $pkg — install may fail"
                ;;
        esac
    done

    if [[ "$package_manager" == "pacman" ]]; then
        # After removing noctalia-qs (or its -git variant), quickshell is gone.
        # The dependency installer will pick it up, but reload the package db
        # so pacman knows the slot is free.
        pkg_sudo pacman -Sy 2>/dev/null || true
    fi
}


_disable_conflict() {
    inir_native_cli install-conflicts disable "$1"
}
