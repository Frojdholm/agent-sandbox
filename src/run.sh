run_usage() {
    cat <<EOF
Usage: $(basename "$0") run [options] [-- <command...>]

Options:
  -H, --harness <name>      Harness to run (default: $HARNESS)
  -w, --workspace <dir>     Host directory to mount RW at /workspace (default: \$PWD)
  --pack <path>             Path to .smolmachine file (default: $PACK_FILE)
  --secret <name=env>       Bind a host env var secret (--secret-env, repeatable)
  --secret-env <name=env>   Bind a host env var secret (repeatable)
  --secret-file <name=path> Bind a host file secret (repeatable)
  --credential <spec>       Bind an HTTPS credential NAME=ENV_VAR@HOST (repeatable)
  --cpus <n>                vCPUs for the machine
  --mem <mib>               Memory in MiB for the machine
  -h, --help                Show this help message
EOF
}

cmd_run() {
    local workspace="$PWD"
    local pack_file=""
    local cpus=""
    local mem=""
    local extra_secret_args=()

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -H|--harness)
                load_harness "$2"
                shift 2
                ;;
            -w|--workspace)
                workspace="$2"
                shift 2
                ;;
            --pack)
                pack_file="$2"
                shift 2
                ;;
            --secret|--secret-env)
                if [[ "$2" == *=* ]]; then
                    extra_secret_args+=(--secret-env "$2")
                else
                    extra_secret_args+=(--secret-env "$2=$2")
                fi
                shift 2
                ;;
            --secret-file)
                extra_secret_args+=(--secret-file "$2")
                shift 2
                ;;
            --credential)
                extra_secret_args+=(--credential "$2")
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
                run_usage
                return 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                echo "Unknown option: $1" >&2
                run_usage >&2
                return 1
                ;;
            *)
                break
                ;;
        esac
    done

    [[ -z "$pack_file" ]] && pack_file="$PACK_FILE"

    if [[ ! -f "$pack_file" ]]; then
        echo "Error: Packed machine not found at $pack_file" >&2
        echo "Run '$(basename "$0") pack --harness $HARNESS' first." >&2
        return 1
    fi

    workspace="$(cd "$workspace" && pwd)"

    local cmd=("${HARNESS_RUN_CMD[@]}")
    if [[ $# -gt 0 ]]; then
        cmd=("$@")
    fi

    local run_args=(
        machine run
        -it
        --from "$pack_file"
        -v "$workspace:/workspace:rw"
        --net
        -w /workspace
        -u sandbox
    )
    [[ -n "$cpus" ]] && run_args+=(--cpus "$cpus")
    [[ -n "$mem" ]] && run_args+=(--mem "$mem")
    append_harness_secret_args run_args
    run_args+=("${extra_secret_args[@]}")

    echo "==> Running ephemeral '$HARNESS' machine with $workspace mounted RW at /workspace..."
    smolvm "${run_args[@]}" -- "${cmd[@]}"
}
