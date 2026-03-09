#!/usr/bin/env bash

# Allow manual exit with Ctrl+C
trap "echo ''; echo 'Manual exit requested. Stopping...'; exit 0" INT

if [ -z "$1" ]; then
  echo "Usage: $0 <iterations>"
  exit 1
fi

for ((i=1; i<=$1; i++)); do
  echo "Iteration $i"
  echo "--------------------------------"

  tmpfile=$(mktemp)

  claude -p "$(cat PROMPT.md)" --output-format text 2>&1 | tee "$tmpfile"

  result=$(cat "$tmpfile")
  rm "$tmpfile"

  if [[ "$result" == *"<promise>COMPLETE</promise>"* ]]; then
    echo "All tasks complete after $i iterations."
    exit 0
  fi

  echo ""
  echo "--- End of iteration $i ---"
  echo ""

done

echo "Reached max iterations ($1)"
exit 1
