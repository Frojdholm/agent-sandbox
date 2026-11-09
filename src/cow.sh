cow_usage() {
    cat <<EOF
Usage: $(basename "$0") cow [options] [-- <command...>]

Options:
  -H, --harness <name>      Harness to run (default: $HARNESS)
  -n, --name <name>         Persistent machine name (default: <repo>-<branch>)
  -w, --workspace <dir>     Git repository directory (default: \$PWD)
  -b, --branch <name>       Branch name for the new worktree (default: <harness>/<timestamp>-<id>)
  --base <ref>              Git ref to base the new worktree branch on (default: HEAD)
  --worktree-dir <dir>      Directory for the new worktree (default: $WORKTREES_DIR/<repo>-<branch>)
  --copy-to <dir>           Optional directory to copy the resulting workspace files into after exit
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

cmd_cow() {
    local workspace="$PWD"
    local machine_name=""
    local branch_name=""
    local base_ref="HEAD"
    local worktree_dir=""
    local copy_to=""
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
            -n|--name)
                machine_name="$2"
                shift 2
                ;;
            -w|--workspace)
                workspace="$2"
                shift 2
                ;;
            -b|--branch)
                branch_name="$2"
                shift 2
                ;;
            --base)
                base_ref="$2"
                shift 2
                ;;
            --worktree-dir)
                worktree_dir="$2"
                shift 2
                ;;
            --copy-to)
                copy_to="$2"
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
                cow_usage
                return 0
                ;;
            --)
                shift
                break
                ;;
            -*)
                echo "Unknown option: $1" >&2
                cow_usage >&2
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

    local repo_root
    if ! repo_root="$(git -C "$workspace" rev-parse --show-toplevel 2>/dev/null)"; then
        echo "Error: $workspace is not inside a git repository." >&2
        return 1
    fi

    local short_id
    short_id="$(random_id)"
    [[ -z "$branch_name" ]] && branch_name="${HARNESS}/$(date +%Y%m%d-%H%M%S)-$short_id"

    local repo_name
    repo_name="$(basename "$repo_root")"
    local default_slug="${repo_name}-$(slugify "$branch_name")"

    [[ -z "$machine_name" ]] && machine_name="$default_slug"

    if [[ -z "$worktree_dir" ]]; then
        mkdir -p "$WORKTREES_DIR"
        worktree_dir="$WORKTREES_DIR/$default_slug"
    fi

    if [[ -e "$worktree_dir" ]]; then
        if [[ -e "$worktree_dir/.git" ]]; then
            echo "==> Reusing existing git worktree at $worktree_dir..."
        else
            echo "Error: Worktree path already exists and is not a git worktree: $worktree_dir" >&2
            return 1
        fi
    else
        echo "==> Creating git worktree at $worktree_dir (branch: $branch_name)..."
        if git -C "$repo_root" rev-parse --verify "refs/heads/$branch_name" >/dev/null 2>&1; then
            git -C "$repo_root" worktree add "$worktree_dir" "$branch_name"
        else
            git -C "$repo_root" worktree add -b "$branch_name" "$worktree_dir" "$base_ref"
        fi
    fi
    worktree_dir="$(cd "$worktree_dir" && pwd)"

    # Preserve the .git worktree pointer file in case the guest modifies or removes it
    local dot_git_content=""
    if [[ -f "$worktree_dir/.git" ]]; then
        dot_git_content="$(cat "$worktree_dir/.git")"
    fi

    local cmd=("${HARNESS_RUN_CMD[@]}")
    if [[ $# -gt 0 ]]; then
        cmd=("$@")
    fi

    local machine_started=0
    cleanup_cow() {
        if [[ "$machine_started" -eq 1 ]]; then
            echo "==> Stopping machine '$machine_name'..."
            smolvm machine stop --name "$machine_name" || true
            machine_started=0
        fi
        if [[ -n "$dot_git_content" ]]; then
            printf '%s\n' "$dot_git_content" >"$worktree_dir/.git"
        fi
    }
    trap cleanup_cow EXIT

    if smolvm machine status --name "$machine_name" >/dev/null 2>&1; then
        echo "==> Reusing existing persistent machine '$machine_name'..."
    else
        local create_args=(
            machine create
            --name "$machine_name"
            --from "$pack_file"
            -v "$worktree_dir:/workspace:staged"
            --net
            -w /workspace
            -u sandbox
        )
        [[ -n "$cpus" ]] && create_args+=(--cpus "$cpus")
        [[ -n "$mem" ]] && create_args+=(--mem "$mem")
        append_harness_secret_args create_args
        create_args+=("${extra_secret_args[@]}")

        echo "==> Creating persistent '$HARNESS' machine '$machine_name' with staged CoW mount from $worktree_dir..."
        smolvm "${create_args[@]}"
    fi

    echo "==> Starting machine '$machine_name'..."
    smolvm machine start --name "$machine_name"
    machine_started=1

    echo "==> Executing '${cmd[*]}' in machine '$machine_name'..."
    local rc=0
    smolvm machine exec -it --name "$machine_name" -w /workspace -u sandbox -- "${cmd[@]}" || rc=$?

    trap - EXIT
    cleanup_cow

    if [[ -n "$copy_to" ]]; then
        echo "==> Copying files from $worktree_dir to $copy_to..."
        mkdir -p "$copy_to"
        tar -C "$worktree_dir" --exclude='.git' -cf - . | tar -C "$copy_to" -xf -
    fi

    echo ""
    echo "==> CoW session complete!"
    echo "    Machine name  : $machine_name"
    echo "    Worktree path : $worktree_dir"
    echo "    Git branch    : $branch_name"
    echo "    Inspect diff  : git -C \"$worktree_dir\" status"
    echo "    Remove later  : smolvm machine delete --name \"$machine_name\" -f && git -C \"$repo_root\" worktree remove \"$worktree_dir\""
    return "$rc"
}
