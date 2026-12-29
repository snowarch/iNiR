#!/bin/sh
# Joins a Wi-Fi network with a password through NetworkManager, an 802.1X one included.
#   wifi-sign-in.sh SSID UUID [PROPERTY VALUE]...
# UUID is the saved profile to change; "" makes one, which stays only if it gets in. The password comes on stdin, as
# lines of nmcli's passwd-file, so it is never in a command line. When the supplicant's log can be read, a refusal ends
# with "refused: certificate", "refused: domain" (both the server's) or "refused: login" on stderr.
# Not `nmcli --ask`: it writes a new password after the saved one, and offers a wrong one again for 90 seconds.
export LC_ALL=C
ssid=$1 uuid=$2
shift 2
secrets=$(cat)
made= retries= watcher= try=

if [ -z "$uuid" ]; then
    # Without autoconnect until it works: NetworkManager would try it at once, with no password.
    said=$(nmcli connection add type wifi con-name "$ssid" ssid "$ssid" connection.autoconnect no connection.auth-retries 1 "$@") || exit
    uuid=$(printf '%s\n' "$said" | sed -n 's/.*(\([0-9a-f-]\{36\}\)).*/\1/p' | tail -n 1)
    made=1
elif [ $# -gt 0 ] || [ -n "$secrets" ]; then
    retries=$(nmcli -g connection.auth-retries connection show uuid "$uuid")
    # The password it had goes, or it would be tried instead of the new one. NetworkManager puts it back when it is
    # only emptied: it has to be a password that is not saved (2) for a moment.
    case $secrets in
        "") nmcli connection modify uuid "$uuid" connection.auth-retries 1 "$@" ;;
        802-1x.*) nmcli connection modify uuid "$uuid" connection.auth-retries 1 "$@" \
                802-1x.password-flags 2 802-1x.private-key-password-flags 2 \
            && nmcli connection modify uuid "$uuid" 802-1x.password-flags 0 802-1x.private-key-password-flags 0 ;;
        *) nmcli connection modify uuid "$uuid" connection.auth-retries 1 "$@" wifi-sec.psk-flags 2 \
            && nmcli connection modify uuid "$uuid" wifi-sec.psk-flags 0 ;;
    esac || exit
fi

finish() {
    code=$?
    trap - EXIT
    [ -z "$watcher" ] || kill "$watcher" $try 2>/dev/null
    if [ -n "$made" ] && [ "$code" -ne 0 ]; then
        nmcli connection delete uuid "$uuid" >/dev/null 2>&1
    elif [ -n "$made" ]; then
        nmcli connection modify uuid "$uuid" connection.autoconnect yes connection.auth-retries -1
    elif [ -n "$retries" ]; then
        nmcli connection modify uuid "$uuid" connection.auth-retries "${retries%% *}"
    fi
    exit "$code"
}
trap finish EXIT
trap 'exit 130' HUP INT TERM

cursor=$(journalctl -q -n 1 -o cat --show-cursor 2>/dev/null | sed -n 's/^-- cursor: //p')
refusal() {
    [ -n "$cursor" ] || return
    case $(journalctl -q -o cat --after-cursor "$cursor" -t wpa_supplicant 2>/dev/null) in
        *TLS-CERT-ERROR*[Dd]omain*) echo "refused: domain" ;;
        *TLS-CERT-ERROR*) echo "refused: certificate" ;;
        # Of the account, of a WPA2 key, of a WPA3 one.
        *EAP-FAILURE* | *WRONG_KEY* | *AUTH-REJECT*auth_type=3*status_code=15*) echo "refused: login" ;;
    esac
}
# The supplicant knows at once, but keeps trying until NetworkManager gives up 25 seconds later. Every wrong try counts
# against the account, and some lock it: the first refusal ends it.
while sleep 1; do
    [ -z "$(refusal)" ] || { nmcli connection down uuid "$uuid"; break; }
done >/dev/null 2>&1 &
watcher=$!

# In the background, so a signal while it tries is answered at once.
if [ -n "$secrets" ]; then
    printf '%s\n' "$secrets" | nmcli connection up uuid "$uuid" passwd-file /dev/stdin >/dev/null &
else
    nmcli connection up uuid "$uuid" >/dev/null &
fi
try=$!
wait "$try"
code=$?
[ "$code" -eq 0 ] || refusal >&2
exit "$code"
