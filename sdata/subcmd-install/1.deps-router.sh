# Dependency installation router for iNiR
# This script is meant to be sourced.

# shellcheck shell=bash

printf "${STY_CYAN}[$0]: 1. Install dependencies${STY_RST}\n"

#####################################################################################
# Route to the appropriate installer based on OS
#####################################################################################

case "$OS_GROUP_ID" in
  arch)
    printf "${STY_GREEN}Using Arch Linux installer${STY_RST}\n"
    source ./sdata/dist-arch/install-deps.sh
    ;;
    
  fedora)
    printf "${STY_GREEN}Using Fedora installer${STY_RST}\n"
    source ./sdata/dist-fedora/install-deps.sh
    ;;
    
  debian|ubuntu)
    printf "${STY_GREEN}Using Debian/Ubuntu installer${STY_RST}\n"
    source ./sdata/dist-debian/install-deps.sh
    ;;
    
  opensuse)
    printf "${STY_YELLOW}openSUSE support is experimental${STY_RST}\n"
    printf "${STY_YELLOW}Using generic installer with guidance${STY_RST}\n"
    source ./sdata/dist-generic/install-deps.sh
    ;;
    
  void)
    printf "${STY_GREEN}Using Void Linux installer${STY_RST}\n"
    if ! inir_void_preflight void-release-profile ./sdata/lib/check-void-release-profile.sh; then
      printf "${STY_RED}Void release-profile preflight failed.${STY_RST}\n" >&2
      printf "${STY_YELLOW}The supported target is Void Linux x86_64 glibc. Set INIR_SKIP_VOID_PROFILE_PREFLIGHT=1 only for unsupported development experiments.${STY_RST}\n" >&2
      return 1
    fi
    if ! inir_void_preflight void-graphics ./sdata/lib/check-void-graphics.sh; then
      printf "${STY_RED}Void graphics preflight failed.${STY_RST}\n" >&2
      printf "${STY_YELLOW}Fix the base Void graphics stack before installing iNiR, or set INIR_SKIP_GRAPHICS_PREFLIGHT=1 to bypass this check deliberately.${STY_RST}\n" >&2
      return 1
    fi
    source ./sdata/dist-void/install-deps.sh
    ;;
    
  aerynos)
    printf "${STY_GREEN}Using AerynOS installer${STY_RST}\n"
    source ./sdata/dist-aerynos/install-deps.sh
    ;;

  gentoo)
    printf "${STY_YELLOW}Gentoo support requires manual configuration${STY_RST}\n"
    printf "${STY_YELLOW}Using generic installer with guidance${STY_RST}\n"
    source ./sdata/dist-generic/install-deps.sh
    ;;
    
  nixos)
    printf "${STY_YELLOW}NixOS requires declarative configuration${STY_RST}\n"
    echo ""
    echo "For NixOS, add iNiR to your configuration.nix or home-manager."
    echo "See: https://inir.space/docs/nixos/"
    echo ""
    echo "Basic steps:"
    echo "  1. Add quickshell and niri to your system packages"
    echo "  2. Clone this repo to ~/.config/quickshell/inir"
    echo "  3. Run: ./setup install --skip-deps"
    echo ""
    
    # going on only installs iNiR's files, which is what -y does too
    if ! tui_confirm "Continue with --skip-deps?" "yes"; then
      exit 0
    fi
    
    # Skip to file installation
    return 0
    ;;
    
  alpine)
    printf "${STY_YELLOW}Alpine Linux support is experimental${STY_RST}\n"
    printf "${STY_YELLOW}Using generic installer with guidance${STY_RST}\n"
    source ./sdata/dist-generic/install-deps.sh
    ;;
    
  generic|*)
    printf "${STY_YELLOW}Using generic installer${STY_RST}\n"
    source ./sdata/dist-generic/install-deps.sh
    ;;
esac
