#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

ProjName="Project"
DIR=""
CompScript=""
Log=""
Editor=""

AiCommand=""

function PrintHelp() {
    cat <<'EOF'
Usage : ./Dev_DWT.sh [-flag ARG] [...]
    Required :
        -c | --CompileScript : path to the project compile script (relative paths ok)
        -e | --Editor        : editor command line, e.g. 'nvim' or 'nvim --clean'
    Optional :
        -r | --Root    : project root directory (default: current directory)
        -l | --LogFile : path to project log file (does not need to exist yet)
        -n | --Name    : name used for the tab titles (default: Project)
        -ai | --AI     : AI command line for the chat tab, e.g. -ai "agy --conversation=abc123"
        -h | --help    : prints this message.
EOF
    exit 0
}

# Resolve a path to absolute without requiring it to exist
ResolvePath() {
    local p="$1"
    [[ "$p" == /* ]] || p="$PWD/$p"
    realpath -m -- "$p"
}

Fail() {
    echo "Error : $1"
    exit "${2:-1}"
}

if [ $# -eq 0 ]; then
    PrintHelp
fi

while [[ $# -gt 0 ]]; do
    case "$1" in
        -r | --Root)
            DIR=$2
            shift 2
            ;;
        -c | --CompileScript)
            CompScript=$2
            shift 2
            ;;
        -l | --LogFile)
            Log=$2
            shift 2
            ;;
        -n | --Name)
            ProjName="$2"
            shift 2
            ;;
        -e | --Editor)
            Editor=$2
            shift 2
            ;;
        -ai | --AI)
            AiCommand=$2
            shift 2
            ;;
        -h | --help)
            PrintHelp
            ;;
        *)
            echo "Unknown Option $1"
            exit 1
            ;;
    esac
done

if [[ -z "$CompScript" || -z "$Editor" ]]; then
    Fail "CompileScript and Editor MUST be provided, see -h | --help" 5
fi

# Default root = current directory
DIR="${DIR:-$PWD}"
DIR=$(ResolvePath "$DIR")
CompScript=$(ResolvePath "$CompScript")

if [ ! -d "$DIR" ]; then
    Fail "$DIR is an invalid directory!" 2
fi

if [ ! -f "$CompScript" ]; then
    Fail "$CompScript is an invalid file!" 2
fi

if [ ! -x "$CompScript" ]; then
    Fail "$CompScript is NOT an executable file!" 3
fi

if [[ -n "$Log" ]]; then
    Log=$(ResolvePath "$Log")
    if [ -d "$Log" ]; then
        Fail "$Log is a directory, not a log file!" 2
    fi
    if [ ! -d "$(dirname "$Log")" ]; then
        Fail "Parent directory of $Log does not exist!" 2
    fi
fi

EditorCmd="${Editor%%[[:space:]]*}"
if ! command -v "$EditorCmd" &> /dev/null; then
    Fail "$EditorCmd is not a callable editor!" 4
fi

# Preflight : we need a working kitty remote control before spawning tabs
if [[ -z "${KITTY_WINDOW_ID:-}" ]]; then
    Fail "Dev_DWT must be run inside a kitty terminal" 6
fi

if ! command -v kitty &> /dev/null; then
    Fail "kitty not found in PATH" 6
fi

if ! kitty @ ls > /dev/null 2>&1; then
    Fail "kitty remote control unavailable, set 'allow_remote_control yes' in kitty.conf" 6
fi

if ! command -v gum &> /dev/null; then
    Fail "gum is required by Watch_Build.sh, please install it" 6
fi

if [[ -n "$Log" ]] && ! command -v bat &> /dev/null; then
    Fail "bat is required to watch the log file, please install it" 6
fi

kitty @ launch \
	--type=tab \
	--dont-take-focus \
	--title "$ProjName | TERM" \
	--cwd="$DIR" \
	bash -c "clear; echo 'Heres your terminal dawg'; exec bash";

kitty @ launch \
	--type=tab \
	--dont-take-focus \
	--title "$ProjName | Compiler" \
	--cwd="$DIR" \
	bash -c 'clear; "$1" "$2" "$3"; exec bash' _ \
		"$SCRIPT_DIR/Watch_Build.sh" "$CompScript" "$DIR";

if [[ -n "$Log" ]]; then
    kitty @ launch \
        --type=tab \
        --dont-take-focus \
        --title "$ProjName | Log view" \
        --cwd="$DIR" \
        bash -c 'clear; "$1" "$2"; exec bash' _ \
            "$SCRIPT_DIR/Watch_Log.sh" "$Log";
fi

if [[ -n "$AiCommand" ]]; then
    kitty @ launch \
        --type=tab \
        --dont-take-focus \
        --title "$ProjName | Ai Chat" \
        --cwd="$DIR" \
        bash -c "clear; $AiCommand; exec bash";
fi

# Set current Tab to the editor
cd "$DIR" || exit 1

echo -ne "\033]0;$ProjName | Editor\007"

bash -c "$Editor ."

exec bash
