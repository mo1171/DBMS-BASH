#!/usr/bin/env bash


# Determine script root directory
DBMS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DBMS_ROOT

# Source configuration
SETTINGS_FILE="${DBMS_ROOT}/config/settings.conf"
if [[ -f "$SETTINGS_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$SETTINGS_FILE"
else
    echo "Warning: Configuration file not found at ${SETTINGS_FILE}, using defaults."
    DATA_DIR="./data"
    DELIMITER=":"
    DEFAULT_MODE="cli"
fi

# Resolve DATA_DIR to absolute path if relative
if [[ "$DATA_DIR" != /* ]]; then
    DATA_DIR="$(cd "${DBMS_ROOT}" && mkdir -p "${DATA_DIR}" && cd "${DATA_DIR}" && pwd)"
fi
export DATA_DIR
export DELIMITER

# Ensure data directory exists
mkdir -p "$DATA_DIR"

show_help() {
    cat <<EOF
Bash DBMS - File-based Database Management System

Usage:
  $(basename "$0") [options]

Options:
  -c, --cli              Launch interactive CLI text menu mode (default)
  -g, --gui              Launch Zenity graphical interface mode
  -s, --sql              Launch interactive SQL console mode
  -h, --help             Display this help message and exit

Configuration:
  Settings are loaded from: ${SETTINGS_FILE}
  Active database path:    ${DATA_DIR}
EOF
}


# Source library modules dynamically
load_libraries() {
    local module
    for module in core validation storage engine cli gui sql; do
        local dir="${DBMS_ROOT}/lib/${module}"
        if [[ -d "$dir" ]]; then
            for script in "${dir}"/*.sh; do
                if [[ -f "$script" ]]; then
                    # shellcheck source=/dev/null
                    source "$script"
                fi
            done
        fi
    done
}

main() {
    local mode="${DEFAULT_MODE:-cli}"

    # Parse command line arguments
    if [[ $# -gt 1 ]]; then
        echo "Error: Only one option is allowed." >&2
        echo "Use --help for usage details." >&2
        exit 1
    fi

    case "${1:-}" in
        ""|-c|--cli)
            mode="cli"
            ;;
        -g|--gui)
            mode="gui"
            ;;
        -s|--sql)
            mode="sql"
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            echo "Use --help for usage details." >&2
            exit 1
            ;;
    esac

    # Load engine and interface libraries
    load_libraries

    # Dispatch to the chosen interface
    case "$mode" in
        cli)
            if declare -f cli_main_menu &>/dev/null; then
                cli_main_menu
            else
                echo "========================================"
                echo "       Bash DBMS - CLI Mode"
                echo "========================================"
                echo "Status: Engine and storage modules loaded."
                echo "Ready for module implementations in lib/."
            fi
            ;;
        gui)
            if declare -f gui_main_menu &>/dev/null; then
                gui_main_menu
            else
                echo "Error: GUI module not loaded." >&2
                exit 1
            fi
            ;;
        sql)
            if declare -f sql_console &>/dev/null; then
                sql_console
            else
                echo "Error: SQL module not loaded." >&2
                exit 1
            fi
            ;;
        *)
            echo "Error: Invalid mode '${mode}'." >&2
            exit 1
            ;;
    esac
}

main "$@"

