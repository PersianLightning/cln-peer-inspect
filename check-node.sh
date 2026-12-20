#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# check-node.sh - Local Lightning Node Fingerprinting & Feature Bit Decoder (CLN)
# Dependencies: bash (4+), jq, lightning-cli
# ==============================================================================

CLI_CMD="lightning-cli"
MODE="single"
VERBOSE=0
TARGET_PUBKEY=""

if (( BASH_VERSINFO[0] < 4 )); then
    echo "Error: Bash 4.0+ is required."
    exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
    echo "Error: jq is required (sudo apt install jq)"
    exit 1
fi

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS] [NODE_PUBKEY]

Inspect a Lightning node locally via Core Lightning (CLN), decode its BOLT #9
feature bits, check peer/channel status, and estimate its implementation.

Modes:
  <NODE_PUBKEY>       Analyze a single node (graph + local peer/channel status)
  -c, --channels      Batch scan all peers with whom you have channels
  -p, --peers         Batch scan all peers in your local peer list

Options:
  -v, --verbose       Single mode: decode every active feature bit by name
                      Batch mode : also show each peer's pubkey & active bits
  --cli "<command>"   Custom lightning-cli command (default: "lightning-cli")
  -h, --help          Show this help message

Examples:
  $(basename "$0") 0222d36d...
  $(basename "$0") -v 0222d36d...
  $(basename "$0") --channels
  $(basename "$0") --peers -v
  $(basename "$0") --cli "lightning-cli --lightning-dir=/mnt/hdd/cln" -c

Disclaimer:
  Client detection is heuristic/probabilistic based on advertised feature bits,
  default color, and CLTV delay. Custom configs, forks, or spoofed metadata can
  affect accuracy.
EOF
}

declare -A BIT_NAMES=(
    [0]="option_data_loss_protect"
    [2]="initial_routing_sync"
    [4]="option_upfront_shutdown_script"
    [6]="gossip_queries"
    [8]="var_onion_optin"
    [10]="gossip_queries_ex"
    [12]="option_static_remotekey"
    [14]="payment_secret"
    [16]="basic_mpp"
    [18]="option_support_large_channel"
    [20]="option_anchor_outputs (legacy)"
    [22]="option_anchors_zero_fee_htlc_tx"
    [24]="option_route_blinding"
    [26]="option_shutdown_anysegwit"
    [28]="option_dual_fund"
    [30]="option_amp [LND]"
    [34]="option_quiesce (stfu)"
    [38]="option_onion_messages"
    [42]="option_provide_storage (peer storage)"
    [44]="option_channel_type"
    [46]="option_scid_alias"
    [48]="option_payment_metadata"
    [50]="option_zeroconf"
    [54]="keysend (bLIP-0003)"
    [60]="option_simple_close"
    [62]="option_splice"
    [148]="option_trampoline_routing [Eclair/Phoenix]"
    [180]="option_simple_taproot_channels [LND]"
    [260]="experimental_accountability [LND]"
    [266]="independent_secrets"
    [512]="option_blake2b [BLAKE2b / XBT]"
    [514]="option_unified_sigs [BLAKE2b fork]"
    [516]="fork_extension_516 [BLAKE2b fork]"
    [2022]="script_enforced_lease [LND]"
)

while [[ $# -gt 0 ]]; do
    case "$1" in
        -v|--verbose)
            VERBOSE=1
            shift
            ;;
        -c|--channels)
            MODE="channels"
            shift
            ;;
        -p|--peers)
            MODE="peers"
            shift
            ;;
        --cli)
            if [[ $# -lt 2 ]]; then
                echo "Error: --cli requires an argument."
                exit 1
            fi
            CLI_CMD="$2"
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        -*)
            echo "Error: Unknown option '$1'"
            echo "Run '$(basename "$0") --help' for usage."
            exit 1
            ;;
        *)
            if [[ -n "$TARGET_PUBKEY" ]]; then
                echo "Error: Unexpected argument '$1'"
                exit 1
            fi
            TARGET_PUBKEY="$1"
            shift
            ;;
    esac
done

if [[ "$MODE" == "single" ]]; then
    if [[ -z "$TARGET_PUBKEY" ]]; then
        usage
        exit 1
    fi
    if [[ ! "$TARGET_PUBKEY" =~ ^(02|03)[0-9a-fA-F]{64}$ ]]; then
        echo "Error: Invalid node pubkey format (expected 66 hex chars starting with 02 or 03)."
        exit 1
    fi
fi

read -r -a CLI_ARR <<< "$CLI_CMD"
run_cli() {
    "${CLI_ARR[@]}" "$@"
}

LOCAL_NET=$(run_cli getinfo 2>/dev/null | jq -r '.network // "unknown"' || echo "unknown")

hex_to_bits() {
    local hex="${1#0x}"
    local len=${#hex}
    local bits=()
    local pos i char val b

    for (( pos=0; pos<len; pos++ )); do
        i=$(( len - 1 - pos ))
        char="${hex:i:1}"
        val=$(( 16#$char ))
        for (( b=0; b<4; b++ )); do
            if (( (val >> b) & 1 )); then
                bits+=( $(( pos * 4 + b )) )
            fi
        done
    done
    echo "${bits[*]}"
}

has_any_bit() {
    local b
    for b in "$@"; do
        [[ " $ACTIVE_BITS " == *" $b "* ]] && return 0
    done
    return 1
}

decode_bit_label() {
    local bit="$1"
    local pair=$(( bit - (bit % 2) ))
    local req_type="Opt"
    (( bit % 2 == 0 )) && req_type="Req"
    local name="${BIT_NAMES[$pair]:-unknown}"
    printf "  - %-5s (%s) : %s\n" "$bit" "$req_type" "$name"
}

analyze_node() {
    local pubkey="$1"

    R_FOUND=1
    R_PUBKEY="$pubkey"
    R_SOURCE=""
    R_PEER_STATUS="Not in peer list (0 shared channels)"
    R_CONNECTED="No"
    R_ALIAS="N/A"
    R_COLOR="N/A"
    R_DELAYS="N/A"
    R_FEATURES=""
    R_CHAIN=""
    R_SHORT_CHAIN="Unknown"
    R_SPLICE="No"
    R_BOLT12="No"
    R_TOTAL=0
    R_SORTED=""
    R_TOP_NAME="Unknown"
    R_TOP_PCT=0
    R_VERDICT="Unknown (Insufficient signals)"
    R_HINTS=()
    ACTIVE_BITS=""

    local node_json peer_json peer_chans_json
    node_json=$(run_cli listnodes "$pubkey" 2>/dev/null | jq -c '.nodes[0] // empty' || true)
    peer_json=$(run_cli listpeers "$pubkey" 2>/dev/null | jq -c '.peers[0] // empty' || true)
    peer_chans_json=$(run_cli listpeerchannels "$pubkey" 2>/dev/null | jq -c '.channels // []' || echo "[]")

    if [[ -z "$node_json" && -z "$peer_json" ]]; then
        R_FOUND=0
        return
    fi

    local node_features="" peer_features=""
    if [[ -n "$node_json" ]]; then
        R_ALIAS=$(jq -r '(.alias // "") | if . == "" then "N/A" else . end' <<< "$node_json")
        R_COLOR=$(jq -r '(.color // "") | if . == "" then "N/A" else . end' <<< "$node_json")
        node_features=$(jq -r '.features // empty' <<< "$node_json")
    fi

    if [[ -n "$peer_json" ]]; then
        peer_features=$(jq -r '.features // empty' <<< "$peer_json")
        local is_conn ch_total ch_normal
        is_conn=$(jq -r '.connected // false' <<< "$peer_json")
        ch_total=$(jq -r 'length' <<< "$peer_chans_json")
        ch_normal=$(jq -r '[.[] | select(.state == "CHANNELD_NORMAL")] | length' <<< "$peer_chans_json")

        if [[ "$is_conn" == "true" ]]; then
            R_CONNECTED="Yes"
            if [[ $ch_total -gt 0 ]]; then
                R_PEER_STATUS="Connected ($ch_total shared channel(s) | $ch_normal normal)"
            else
                R_PEER_STATUS="Connected (Peer only - 0 shared channels)"
            fi
        else
            R_CONNECTED="No"
            if [[ $ch_total -gt 0 ]]; then
                R_PEER_STATUS="Disconnected ($ch_total shared channel(s) | $ch_normal normal)"
            else
                R_PEER_STATUS="Disconnected (0 shared channels)"
            fi
        fi
    fi

    if [[ -n "$node_json" && -n "$peer_json" ]]; then
        R_SOURCE="Graph (listnodes) + Local Peer (listpeers)"
        R_FEATURES="${node_features:-$peer_features}"
    elif [[ -n "$node_json" ]]; then
        R_SOURCE="Graph (listnodes)"
        R_FEATURES="$node_features"
    else
        R_SOURCE="Local Peer only (listpeers - private/unannounced)"
        R_FEATURES="$peer_features"
    fi

    local delays
    delays=$(run_cli listchannels source="$pubkey" 2>/dev/null | jq -r '[.channels[]?.delay] | unique | join(", ")' || true)
    [[ -n "$delays" ]] && R_DELAYS="$delays"

    if [[ -n "$R_FEATURES" && "$R_FEATURES" != "null" ]]; then
        ACTIVE_BITS=$(hex_to_bits "$R_FEATURES")
    fi

    if [[ -z "$ACTIVE_BITS" ]]; then
        R_CHAIN="Unknown (No features advertised)"
        R_SHORT_CHAIN="Unknown"
    elif has_any_bit 512; then
        R_CHAIN="BLAKE2b / XBT (option_blake2b bit 512 - Required)"
        R_SHORT_CHAIN="BLAKE2b/XBT"
    elif has_any_bit 513; then
        R_CHAIN="BLAKE2b / XBT (option_blake2b bit 513 - Optional)"
        R_SHORT_CHAIN="BLAKE2b/XBT"
    else
        R_CHAIN="Bitcoin / SHA-256 (No option_blake2b | local net: $LOCAL_NET)"
        R_SHORT_CHAIN="BTC/SHA256"
    fi

    if has_any_bit 62 63; then
        R_SPLICE="Yes"
    fi
    if has_any_bit 24 25 && has_any_bit 38 39; then
        R_BOLT12="Yes"
    fi

    local score_lnd=0 score_cln=0 score_eclair=0 score_ldk=0
    local is_lnd=0 is_eclair=0

    if has_any_bit 2022 2023; then
        R_HINTS+=("LND exclusive: script_enforced_lease (bit 2022/2023)")
        score_lnd=$(( score_lnd + 55 ))
        is_lnd=1
    fi
    if has_any_bit 260 261; then
        R_HINTS+=("LND exclusive: experimental_accountability (bit 260/261)")
        score_lnd=$(( score_lnd + 35 ))
        is_lnd=1
    fi
    if has_any_bit 180 181; then
        R_HINTS+=("LND strong signal: simple_taproot_channels (bit 180/181)")
        score_lnd=$(( score_lnd + 35 ))
        is_lnd=1
    fi
    if has_any_bit 30 31; then
        R_HINTS+=("LND strong signal: AMP (bit 30/31)")
        score_lnd=$(( score_lnd + 40 ))
        is_lnd=1
    fi

    if has_any_bit 148 149; then
        R_HINTS+=("Eclair / Phoenix strong signal: Trampoline routing (bit 148/149)")
        score_eclair=$(( score_eclair + 65 ))
        is_eclair=1
    fi

    if has_any_bit 44; then
        R_HINTS+=("Required option_channel_type (bit 44 - typical LND)")
        score_lnd=$(( score_lnd + 10 ))
    elif has_any_bit 45; then
        R_HINTS+=("Optional option_channel_type (bit 45 - typical CLN/LDK)")
        score_cln=$(( score_cln + 12 ))
        score_ldk=$(( score_ldk + 5 ))
    fi

    if has_any_bit 10 11 && [[ $is_lnd -eq 0 ]]; then
        R_HINTS+=("gossip_queries_ex (bit 10/11 - common in CLN/Eclair)")
        score_cln=$(( score_cln + 15 ))
        score_eclair=$(( score_eclair + 5 ))
    fi

    if has_any_bit 28 29; then
        if [[ $is_lnd -eq 1 ]]; then
            R_HINTS+=("Dual-fund enabled on LND fork (bit 28/29)")
        elif [[ $is_eclair -eq 1 ]]; then
            R_HINTS+=("Dual-fund on Eclair (bit 28/29)")
            score_eclair=$(( score_eclair + 15 ))
        else
            R_HINTS+=("Dual-fund (bit 28/29 - CLN / Eclair)")
            score_cln=$(( score_cln + 25 ))
            score_eclair=$(( score_eclair + 10 ))
        fi
    fi

    if has_any_bit 62 63; then
        if [[ $is_lnd -eq 1 ]]; then
            R_HINTS+=("Splicing enabled on LND fork (bit 62/63)")
        elif [[ $is_eclair -eq 1 ]]; then
            R_HINTS+=("Splicing on Eclair (bit 62/63)")
            score_eclair=$(( score_eclair + 15 ))
        else
            R_HINTS+=("Splicing (bit 62/63 - CLN / Eclair)")
            score_cln=$(( score_cln + 20 ))
            score_eclair=$(( score_eclair + 10 ))
        fi
    fi

    if has_any_bit 38 39; then
        if [[ $is_lnd -eq 1 ]]; then
            R_HINTS+=("Onion messages enabled on LND fork (bit 38/39)")
        elif [[ $is_eclair -eq 1 ]]; then
            R_HINTS+=("Onion messages on Eclair (bit 38/39)")
            score_eclair=$(( score_eclair + 10 ))
        elif ! has_any_bit 10 11 28 29 62 63; then
            R_HINTS+=("Onion messages without gossip_queries_ex/splicing (LDK / CLN)")
            score_ldk=$(( score_ldk + 30 ))
            score_cln=$(( score_cln + 10 ))
        else
            R_HINTS+=("Onion messages (bit 38/39 - CLN / LDK)")
            score_cln=$(( score_cln + 20 ))
            score_ldk=$(( score_ldk + 10 ))
        fi
    fi

    if has_any_bit 24 25; then
        R_HINTS+=("Route blinding / BOLT 12 capable (bit 24/25)")
        if [[ $is_lnd -eq 0 && $is_eclair -eq 0 ]]; then
            score_cln=$(( score_cln + 5 ))
            score_ldk=$(( score_ldk + 10 ))
        fi
    fi

    if has_any_bit 514 515; then
        R_HINTS+=("Unified signatures / fork extension (bit 514/515)")
    fi

    local color_lc="${R_COLOR,,}"
    local pubkey_prefix="${pubkey:0:6}"
    pubkey_prefix="${pubkey_prefix,,}"

    if [[ "$color_lc" == "3399ff" ]]; then
        R_HINTS+=("Default LND color (#3399ff)")
        score_lnd=$(( score_lnd + 20 ))
    elif [[ "$color_lc" == "$pubkey_prefix" ]]; then
        R_HINTS+=("Default CLN color (first 6 chars of pubkey)")
        score_cln=$(( score_cln + 35 ))
    fi

    if [[ ", $R_DELAYS," == *", 80,"* ]]; then
        R_HINTS+=("Delay 80 (LND default)")
        score_lnd=$(( score_lnd + 15 ))
    fi
    if [[ ", $R_DELAYS," == *", 34,"* ]]; then
        R_HINTS+=("Delay 34 (CLN default)")
        score_cln=$(( score_cln + 25 ))
    fi
    if [[ ", $R_DELAYS," == *", 144,"* ]]; then
        R_HINTS+=("Delay 144 (Eclair default)")
        score_eclair=$(( score_eclair + 20 ))
        score_ldk=$(( score_ldk + 5 ))
    fi
    if [[ ", $R_DELAYS," == *", 72,"* ]]; then
        R_HINTS+=("Delay 72 (LDK common default)")
        score_ldk=$(( score_ldk + 20 ))
    fi
    if [[ ", $R_DELAYS," == *", 40,"* ]]; then
        R_HINTS+=("Delay 40 (Legacy LND / CLN default)")
        score_lnd=$(( score_lnd + 8 ))
        score_cln=$(( score_cln + 5 ))
    fi

    R_TOTAL=$(( score_lnd + score_cln + score_eclair + score_ldk ))

    if [[ $R_TOTAL -gt 0 ]]; then
        local pct_lnd pct_cln pct_eclair pct_ldk sum_pct diff conf
        pct_lnd=$(( (score_lnd * 100 + R_TOTAL / 2) / R_TOTAL ))
        pct_cln=$(( (score_cln * 100 + R_TOTAL / 2) / R_TOTAL ))
        pct_eclair=$(( (score_eclair * 100 + R_TOTAL / 2) / R_TOTAL ))
        pct_ldk=$(( (score_ldk * 100 + R_TOTAL / 2) / R_TOTAL ))

        R_SORTED=$(printf "LND:%d\nCLN:%d\nEclair:%d\nLDK:%d\n" "$pct_lnd" "$pct_cln" "$pct_eclair" "$pct_ldk" | sort -t':' -k2 -nr)
        R_TOP_NAME=$(head -n1 <<< "$R_SORTED" | cut -d':' -f1)
        sum_pct=$(( pct_lnd + pct_cln + pct_eclair + pct_ldk ))
        diff=$(( 100 - sum_pct ))

        if [[ $diff -ne 0 ]]; then
            case "$R_TOP_NAME" in
                LND)    pct_lnd=$(( pct_lnd + diff )) ;;
                CLN)    pct_cln=$(( pct_cln + diff )) ;;
                Eclair) pct_eclair=$(( pct_eclair + diff )) ;;
                LDK)    pct_ldk=$(( pct_ldk + diff )) ;;
            esac
            R_SORTED=$(printf "LND:%d\nCLN:%d\nEclair:%d\nLDK:%d\n" "$pct_lnd" "$pct_cln" "$pct_eclair" "$pct_ldk" | sort -t':' -k2 -nr)
        fi

        R_TOP_PCT=$(head -n1 <<< "$R_SORTED" | cut -d':' -f2)

        if [[ $R_TOP_PCT -ge 80 ]]; then
            conf="High confidence"
        elif [[ $R_TOP_PCT -ge 55 ]]; then
            conf="Medium confidence"
        else
            conf="Low confidence"
        fi

        R_VERDICT="$R_TOP_NAME ($R_TOP_PCT% - $conf)"
    fi
}

print_disclaimer() {
    echo "Note: Client detection is heuristic/probabilistic based on advertised"
    echo "      feature bits, default color, and CLTV delay. Custom configs,"
    echo "      forks, or modified metadata may reduce accuracy."
}

run_single_mode() {
    analyze_node "$TARGET_PUBKEY"

    if [[ $R_FOUND -eq 0 ]]; then
        echo "Node not found in public graph or local peers."
        echo "Hint: Connect first with: $CLI_CMD connect <pubkey>@<ip>:<port>"
        exit 1
    fi

    echo "=========================================="
    echo "Pubkey   : $R_PUBKEY"
    echo "Source   : $R_SOURCE"
    echo "Peer     : $R_PEER_STATUS"
    echo "Alias    : $R_ALIAS"
    echo "Chain    : $R_CHAIN"
    echo "Color    : $R_COLOR"
    echo "Delays   : $R_DELAYS"
    echo "Features : ${R_FEATURES:-N/A}"
    echo "Bits     : ${ACTIVE_BITS:-None}"

    if [[ $VERBOSE -eq 1 && -n "$ACTIVE_BITS" ]]; then
        echo "------------------------------------------"
        echo "Decoded Bits (Req=Mandatory, Opt=Optional):"
        local b
        for b in $ACTIVE_BITS; do
            decode_bit_label "$b"
        done
    elif [[ -n "$ACTIVE_BITS" ]]; then
        echo "           (Use -v to decode all bit names)"
    fi

    echo "------------------------------------------"
    echo "Signals  :"
    if [[ ${#R_HINTS[@]} -eq 0 ]]; then
        echo "  - No distinguishing signals found"
    else
        local h
        for h in "${R_HINTS[@]}"; do
            echo "  - $h"
        done
    fi

    echo "------------------------------------------"
    echo "Probability:"
    if [[ $R_TOTAL -eq 0 ]]; then
        echo "  - Unknown"
    else
        local name pct
        while IFS=':' read -r name pct; do
            if [[ $pct -gt 0 ]]; then
                printf "  - %-7s : %3d%%\n" "$name" "$pct"
            fi
        done <<< "$R_SORTED"
    fi

    echo "------------------------------------------"
    echo "Verdict  : $R_VERDICT"
    echo "=========================================="
    print_disclaimer
}

run_batch_mode() {
    local pubkeys="" title=""
    if [[ "$MODE" == "channels" ]]; then
        title="Channel Peers Scan"
        pubkeys=$(run_cli listpeerchannels 2>/dev/null | jq -r '[.channels[]?.peer_id] | unique | .[]' || true)
    else
        title="All Local Peers Scan"
        pubkeys=$(run_cli listpeers 2>/dev/null | jq -r '[.peers[]?.id] | unique | .[]' || true)
    fi

    if [[ -z "$pubkeys" ]]; then
        echo "No peers found for mode: --$MODE"
        exit 0
    fi

    local cnt_total=0 cnt_lnd=0 cnt_cln=0 cnt_eclair=0 cnt_ldk=0 cnt_unknown=0
    local cnt_splice=0 cnt_bolt12=0 cnt_blake2b=0 cnt_online=0

    echo "======================================================================================"
    printf "%-20s %-7s %-5s %-6s %-6s %-7s %-6s %-12s\n" \
        "ALIAS" "CLIENT" "CONF" "SPLICE" "BOLT12" "DELAY" "CONN" "CHAIN"
    echo "--------------------------------------------------------------------------------------"

    local pk alias_short delay_short conf_str
    while IFS= read -r pk; do
        [[ -z "$pk" ]] && continue
        analyze_node "$pk"
        cnt_total=$(( cnt_total + 1 ))

        case "$R_TOP_NAME" in
            LND)    cnt_lnd=$(( cnt_lnd + 1 )) ;;
            CLN)    cnt_cln=$(( cnt_cln + 1 )) ;;
            Eclair) cnt_eclair=$(( cnt_eclair + 1 )) ;;
            LDK)    cnt_ldk=$(( cnt_ldk + 1 )) ;;
            *)      cnt_unknown=$(( cnt_unknown + 1 )) ;;
        esac

        [[ "$R_SPLICE" == "Yes" ]] && cnt_splice=$(( cnt_splice + 1 ))
        [[ "$R_BOLT12" == "Yes" ]] && cnt_bolt12=$(( cnt_bolt12 + 1 ))
        [[ "$R_SHORT_CHAIN" == "BLAKE2b/XBT" ]] && cnt_blake2b=$(( cnt_blake2b + 1 ))
        [[ "$R_CONNECTED" == "Yes" ]] && cnt_online=$(( cnt_online + 1 ))

        alias_short="${R_ALIAS:0:19}"
        delay_short="${R_DELAYS:0:7}"
        if [[ "$R_TOP_NAME" == "Unknown" ]]; then
            conf_str="-"
        else
            conf_str="${R_TOP_PCT}%"
        fi

        printf "%-20s %-7s %-5s %-6s %-6s %-7s %-6s %-12s\n" \
            "$alias_short" "$R_TOP_NAME" "$conf_str" "$R_SPLICE" "$R_BOLT12" "$delay_short" "$R_CONNECTED" "$R_SHORT_CHAIN"

        if [[ $VERBOSE -eq 1 ]]; then
            echo "  └─ Pubkey: $pk | Bits: ${ACTIVE_BITS:-None}"
        fi
    done <<< "$pubkeys"

    echo "======================================================================================"
    echo "$title Summary ($cnt_total unique peers | $cnt_online connected):"

    local pct
    if [[ $cnt_lnd -gt 0 ]]; then
        pct=$(( (cnt_lnd * 100 + cnt_total / 2) / cnt_total ))
        printf "  - LND     : %2d peers (%3d%%)\n" "$cnt_lnd" "$pct"
    fi
    if [[ $cnt_cln -gt 0 ]]; then
        pct=$(( (cnt_cln * 100 + cnt_total / 2) / cnt_total ))
        printf "  - CLN     : %2d peers (%3d%%)\n" "$cnt_cln" "$pct"
    fi
    if [[ $cnt_eclair -gt 0 ]]; then
        pct=$(( (cnt_eclair * 100 + cnt_total / 2) / cnt_total ))
        printf "  - Eclair  : %2d peers (%3d%%)\n" "$cnt_eclair" "$pct"
    fi
    if [[ $cnt_ldk -gt 0 ]]; then
        pct=$(( (cnt_ldk * 100 + cnt_total / 2) / cnt_total ))
        printf "  - LDK     : %2d peers (%3d%%)\n" "$cnt_ldk" "$pct"
    fi
    if [[ $cnt_unknown -gt 0 ]]; then
        pct=$(( (cnt_unknown * 100 + cnt_total / 2) / cnt_total ))
        printf "  - Unknown : %2d peers (%3d%%)\n" "$cnt_unknown" "$pct"
    fi

    echo "--------------------------------------------------------------------------------------"
    printf "  - Splicing capable : %d/%d (%d%%)\n" "$cnt_splice" "$cnt_total" "$(( (cnt_splice * 100 + cnt_total / 2) / cnt_total ))"
    printf "  - BOLT 12 capable  : %d/%d (%d%%)\n" "$cnt_bolt12" "$cnt_total" "$(( (cnt_bolt12 * 100 + cnt_total / 2) / cnt_total ))"
    printf "  - BLAKE2b / XBT    : %d/%d (%d%%)\n" "$cnt_blake2b" "$cnt_total" "$(( (cnt_blake2b * 100 + cnt_total / 2) / cnt_total ))"
    echo "======================================================================================"
    print_disclaimer
}

if [[ "$MODE" == "single" ]]; then
    run_single_mode
else
    run_batch_mode
fi
