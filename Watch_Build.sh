#!/bin/bash

CompileScript=$1
ProjectRootDir=$2

if ! command -v gum &> /dev/null; then
   echo "Gum could not be found, Please install Gum"
   exit 5
fi

if [[ -z "$CompileScript" || -z "$ProjectRootDir" ]]; then
   echo "Usage: ./Watch_Build.sh <Path/To/CompileScript> <Path/To/Project/Root>"
   exit 1
fi

# Resolve relative paths to absolute
[[ "$CompileScript" == /* ]] || CompileScript="$PWD/$CompileScript"
[[ "$ProjectRootDir" == /* ]] || ProjectRootDir="$PWD/$ProjectRootDir"
CompileScript=$(realpath -m -- "$CompileScript")
ProjectRootDir=$(realpath -m -- "$ProjectRootDir")

if [[ ! -d "$ProjectRootDir" ]]; then
   echo "Invalid Directory : $ProjectRootDir"
   exit 2
fi

if [ ! -f "$CompileScript" ]; then
   echo "Invalid Compile Script : $CompileScript"
   exit 3
fi

if [ ! -x "$CompileScript" ]; then
   echo "Is not Executable! : $CompileScript"
   exit 4
fi

# Prevent duplicate watchers for the same project
if ! command -v flock &> /dev/null; then
   echo "flock could not be found, please install util-linux"
   exit 7
fi
LOCKFILE="${XDG_RUNTIME_DIR:-/tmp}/dwt-$(printf '%s' "$ProjectRootDir" | sha256sum | cut -c1-16).lock"
exec 9>"$LOCKFILE"
if ! flock -n 9; then
   echo "Another Watch_Build is already running for : $ProjectRootDir"
   exit 7
fi

# Collect existing watch directories
watch_dirs=()
for dir in src Source Resource Resources; do
   if [[ -d "$ProjectRootDir/$dir" ]]; then
      watch_dirs+=("$ProjectRootDir/$dir")
   fi
done

if [[ ${#watch_dirs[@]} -eq 0 ]]; then
   echo "No watchable directories found in : $ProjectRootDir | (expected one of: src/ Source/ Resource/ Resources/)"
   exit 6
fi

# Built-in ignores : editor swap/backup files should never trigger a build
default_ignore_args=(
   -not -path '*~'
   -not -path '*.swp'
   -not -path '*.swo'
   -not -path '*.tmp'
   -not -path '*.temp'
   -not -path '*.bak'
   -not -path '*.orig'
   -not -path '*.DS_Store'
   -not -path '*Thumbs.db'
)

# Load ignore patterns from .dwtignore in the project root.
# Each non-empty, non-comment line is a 'find -path' style glob matched
# against the full path, e.g. :  */bin/*   */obj/*   *.log   Latest.log
ignore_args=()
user_patterns=0
IGNORE_FILE="$ProjectRootDir/.dwtignore"
if [[ -f "$IGNORE_FILE" ]]; then
   while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%%#*}"
      line="${line#"${line%%[![:space:]]*}"}"
      line="${line%"${line##*[![:space:]]}"}"
      [[ -z "$line" ]] && continue
      ignore_args+=(-not -path "$line")
      user_patterns=$((user_patterns + 1))
   done < "$IGNORE_FILE"
   [[ $user_patterns -gt 0 ]] && echo "Loaded $user_patterns ignore pattern(s) from .dwtignore"
fi

# Function to calculate hash of directory contents
calculate_hash() {
   find "${watch_dirs[@]}" -type f \
      "${default_ignore_args[@]}" "${ignore_args[@]}" \
      -exec sha256sum {} + 2>/dev/null | sort | sha256sum | cut -d' ' -f1
}

echo "Watching ${watch_dirs[*]} for changes (adaptive polling, max 5s)..."
echo "Press [c] (or Enter/Space) anytime to force a compile"

PIDFILE=$(mktemp /tmp/dwt-build-XXXXXX.pid)
rm -f "$PIDFILE"

# Initial hash
previous_hash=$(calculate_hash)
pending_hash=""
current_interval=2
max_interval=5
LAUNCH_PID=0

# Launch the compile script in its own session so it can be killed as a group.
# The inner bash writes its real PID to $PIDFILE (setsid may fork, making $! wrong).
Launch() {
   local -n outPID=$1
   rm -f "$PIDFILE"
   setsid env \
      DWT_PIDFILE="$PIDFILE" \
      DWT_ROOT="$ProjectRootDir" \
      DWT_COMPILE="$CompileScript" \
      bash -c '
         echo $$ >"$DWT_PIDFILE"
         cd "$DWT_ROOT" || exit 1
         "$DWT_COMPILE"
         ec=$?
         if (( ec != 0 )); then
            printf "\n\033[31m[DWT] Compile exited with code %d\033[0m\n" "$ec"
            if command -v notify-send > /dev/null 2>&1; then
               notify-send -a "DWT-Dev" "Build failed" "$(basename "$DWT_ROOT") (exit $ec)" 2>/dev/null || true
            fi
         fi
      ' &
   outPID=$!
}

Cleanup() {
   local pid=""
   [[ -s "$PIDFILE" ]] && pid=$(<"$PIDFILE")
   if [[ -n "$pid" ]]; then
      kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
   fi
   if (( LAUNCH_PID != 0 )); then
      kill -- "-$LAUNCH_PID" 2>/dev/null || kill "$LAUNCH_PID" 2>/dev/null || true
      wait "$LAUNCH_PID" 2>/dev/null || true
   fi
}
trap 'Cleanup; rm -f "$PIDFILE"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

if [[ $(gum choose "Compile then wait" "Wait for change instead" --header="Choose :") == "Compile then wait" ]]; then
   Launch LAUNCH_PID
fi

while true; do
   # Wait for the poll interval ; pressing c / Enter / Space wakes us early
   # and forces a compile (works around not being able to watch per-file)
   key=""
   if [[ -t 0 ]]; then
      read -t "$current_interval" -n 1 key 2>/dev/null || true
   else
      sleep "$current_interval"
   fi

   if [[ "$key" == "c" || "$key" == "C" || "$key" == $'\n' || "$key" == " " ]]; then
      echo "Manual compile triggered"
      Cleanup
      Launch LAUNCH_PID
      previous_hash=$(calculate_hash)
      pending_hash=""
      current_interval=2
      continue
   fi

   current_hash=$(calculate_hash)

   if [ "$current_hash" != "$previous_hash" ]; then
      current_interval=2  # Poll fast while changes are in flight

      if [ "$current_hash" == "$pending_hash" ]; then
         # Hash stayed the same across a full interval : stable, compile
         pending_hash=""
         echo "Change stabilized. Compiling"

         Cleanup
         Launch LAUNCH_PID
         previous_hash=$current_hash
      else
         # Changed, but may still be mid-save : wait one more cycle
         pending_hash=$current_hash
      fi
   else
      pending_hash=""
      # No change, increase interval (adaptive polling)
      if [ "$current_interval" -lt "$max_interval" ]; then
         current_interval=$((current_interval + 1))
      fi
   fi
done
