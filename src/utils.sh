usage() {
    cat <<EOF
Usage: $(basename "$0") [--harness <name>] <command> [options] [-- <command...>]

Commands:
  pack        Build embedded Dockerfile, optionally log in interactively, and save packed machine
  run         Run harness with the current directory mounted RW at /workspace
  cow         Create a new git worktree and run harness on a CoW (:staged) mount
  harnesses   List available embedded harnesses

Global Options:
  -H, --harness <name>  Harness to use (default: $DEFAULT_HARNESS, env: AGENT_SANDBOX_HARNESS)
                        Available: ${AVAILABLE_HARNESSES[*]}

Run '$(basename "$0") <command> --help' for command-specific options.
EOF
}

cmd_harnesses() {
    echo "Available harnesses (default: $DEFAULT_HARNESS):"
    local h
    for h in "${AVAILABLE_HARNESSES[@]}"; do
        load_harness "$h"
        local marker=" "
        [[ "$h" == "$DEFAULT_HARNESS" ]] && marker="*"
        printf " %s %-12s %s (pack: %s)\n" "$marker" "$h" "$HARNESS_DESCRIPTION" "$PACK_FILE"
    done
}

append_harness_secret_args() {
    local -n _out_args="$1"
    local entry var_name host_var
    for entry in "${HARNESS_SECRET_ENVS[@]}"; do
        if [[ "$entry" == *=* ]]; then
            var_name="${entry%%=*}"
            host_var="${entry#*=}"
        else
            var_name="$entry"
            host_var="$entry"
        fi
        if [[ -n "${!host_var:-}" ]]; then
            _out_args+=(--secret-env "${var_name}=${host_var}")
        fi
    done

    local cred_name
    for entry in "${HARNESS_CREDENTIALS[@]}"; do
        cred_name="${entry%%=*}"
        if [[ -n "${!cred_name:-}" ]]; then
            _out_args+=(--credential "$entry")
        fi
    done
}

random_id() {
    LC_ALL=C tr -dc 'a-f0-9' </dev/urandom | head -c 6 || printf '%06x' "$$"
}

slugify() {
    printf '%s' "$1" | tr -cs 'a-zA-Z0-9._-' '-' | sed 's/^-*//; s/-*$//'
}
