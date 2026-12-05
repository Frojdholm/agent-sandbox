pack_usage() {
    cat <<EOF
Usage: $(basename "$0") pack [options] [-- <login-command...>]

Options:
  -H, --harness <name>  Harness to pack (default: $HARNESS)
  -o, --output <path>   Output base path for pack (default: $PACK_BASE)
  --uid <uid>           UID for sandbox user (default: current UID)
  --gid <gid>           GID for sandbox user (default: current GID)
  --cpus <n>            vCPUs for the machine
  --mem <mib>           Memory in MiB for the machine
  -h, --help            Show this help message
EOF
}

cmd_pack() {
    local output_base=""
    local uid
    local gid
    uid="$(id -u)"
    gid="$(id -g)"
    local cpus=""
    local mem=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -H|--harness)
                load_harness "$2"
                shift 2
                ;;
            -o|--output)
                output_base="${2%.smolmachine}"
                shift 2
                ;;
            --uid)
                uid="$2"
                shift 2
                ;;
            --gid)
                gid="$2"
                shift 2
                ;;
            --cpus)
                cpus="$2"
                shift 2
                ;;
            --mem|--memory)
                mem="$2"
                shift 2
                ;;
            -h|--help)
                pack_usage
                return 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                echo "Unknown option: $1" >&2
                pack_usage >&2
                return 1
                ;;
            *)
                break
                ;;
        esac
    done

    [[ -z "$output_base" ]] && output_base="$PACK_BASE"

    local login_cmd=("${HARNESS_LOGIN_CMD[@]}")
    if [[ $# -gt 0 ]]; then
        login_cmd=("$@")
    fi

    local builder_name="${HARNESS}-pack-builder-$(random_id)"
    local image_tag="agent-sandbox-${HARNESS}:${builder_name}"
    mkdir -p "$(dirname "$output_base")"

    local create_args=(
        machine create
        --name "$builder_name"
        --image -
        --net
        -w /workspace
        -u sandbox
    )
    [[ -n "$cpus" ]] && create_args+=(--cpus "$cpus")
    [[ -n "$mem" ]] && create_args+=(--mem "$mem")

    cleanup_pack() {
        local bname="${1:-}"
        local itag="${2:-}"
        [[ -n "$bname" ]] && smolvm machine delete --name "$bname" -f >/dev/null 2>&1 || true
        [[ -n "$itag" ]] && docker rmi "$itag" >/dev/null 2>&1 || true
    }
    trap "cleanup_pack $(printf '%q %q' "$builder_name" "$image_tag")" EXIT

    echo "==> Building embedded Dockerfile for harness '$HARNESS' ($image_tag)..."
    emit_dockerfile "$HARNESS" | docker build \
        --build-arg "UID=$uid" \
        --build-arg "GID=$gid" \
        -t "$image_tag" \
        -

    echo "==> Piping docker save archive to smolvm..."
    docker save "$image_tag" | smolvm "${create_args[@]}"

    if [[ ${#login_cmd[@]} -gt 0 ]]; then
        echo "==> Starting builder machine '$builder_name'..."
        smolvm machine start --name "$builder_name"

        echo "==> Launching '${login_cmd[*]}' for interactive login..."
        echo "    (Exit once authentication is complete to stop and pack the machine.)"
        smolvm machine exec -it --name "$builder_name" -w /workspace -u sandbox -- "${login_cmd[@]}" || true

        echo "==> Stopping builder machine..."
        smolvm machine stop --name "$builder_name"
    else
        echo "==> No interactive login required for harness '$HARNESS'; skipping login step."
        smolvm machine start --name "$builder_name"
        smolvm machine stop --name "$builder_name"
    fi

    rm -f "$output_base" "${output_base}.smolmachine"
    echo "==> Packing machine to ${output_base}.smolmachine..."
    smolvm pack create --from-vm "$builder_name" -o "$output_base"

    trap - EXIT
    cleanup_pack "$builder_name" "$image_tag"

    echo "==> Packed machine ready at: ${output_base}.smolmachine"
}
