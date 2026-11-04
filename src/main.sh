main() {
    load_harness "$DEFAULT_HARNESS"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -H|--harness)
                load_harness "$2"
                shift 2
                ;;
            *)
                break
                ;;
        esac
    done

    local subcommand="${1:-}"
    if [[ -z "$subcommand" ]]; then
        usage >&2
        return 1
    fi
    shift

    case "$subcommand" in
        pack)
            cmd_pack "$@"
            ;;
        run)
            cmd_run "$@"
            ;;
        cow)
            cmd_cow "$@"
            ;;
        harnesses|list-harnesses)
            cmd_harnesses "$@"
            ;;
        -h|--help|help)
            usage
            ;;
        *)
            echo "Unknown command: $subcommand" >&2
            usage >&2
            return 1
            ;;
    esac
}

main "$@"
