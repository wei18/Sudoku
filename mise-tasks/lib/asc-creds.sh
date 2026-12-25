# shellcheck shell=bash
# Shared ASC API credential loader for tasks that run ASCRegister.
# Source it, then call `load_asc_creds <repo-root>`. Sets ASC_KEY_ID,
# ASC_ISSUER and ASC_KEY_RESOLVED (absolute .p8 path). Never echoes a value.
# Reads the same three secrets/.env keys as ASCRegister and tf:upload.

load_asc_creds() {
    local repo_root="$1"
    local env_file="$repo_root/secrets/.env"
    if [[ ! -f "$env_file" ]]; then
        echo "error: $env_file not found. Copy secrets/.env.example → secrets/.env and fill the ASC_* keys." >&2
        exit 1
    fi
    # shellcheck disable=SC1090
    source "$env_file"
    local key_path="${ASC_API_KEY_PATH:-}"
    ASC_KEY_ID="${ASC_API_KEY_ID:-}"
    ASC_ISSUER="${ASC_API_ISSUER_ID:-}"
    local missing=()
    [[ -n "$ASC_KEY_ID" && "$ASC_KEY_ID" != REPLACE_KEY_ID ]]                   || missing+=("ASC_API_KEY_ID")
    [[ -n "$ASC_ISSUER" && "$ASC_ISSUER" != 00000000-0000-0000-0000-000000000000 ]] || missing+=("ASC_API_ISSUER_ID")
    if [[ ${#missing[@]} -gt 0 ]]; then
        echo "error: secrets/.env is missing real values for: ${missing[*]}" >&2
        exit 1
    fi
    [[ "$key_path" = /* ]] || key_path="$repo_root/$key_path"
    if [[ ! -f "$key_path" ]]; then
        echo "error: ASC API key not found at '$key_path' (ASC_API_KEY_PATH in secrets/.env)." >&2
        exit 1
    fi
    ASC_KEY_RESOLVED="$key_path"
}
