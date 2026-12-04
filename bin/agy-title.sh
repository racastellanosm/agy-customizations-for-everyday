#!/usr/bin/env bash
set -u

INPUT=$(cat)

if [ -z "$INPUT" ]; then
  printf '%s\n' "Antigravity"
  exit 0
fi

TITLE=$(printf '%s' "$INPUT" | jq -r '
  def clean: gsub("[\\r\\n\\t]+"; " ") | gsub("  +"; " ") | sub("^ "; "") | sub(" $"; "");
  ((.conversation_title // .title // "") | tostring | clean) as $t
  | if ($t | length) > 0 then
      $t
    else
      ((.workspace.current_dir // .workspace.project_dir // .cwd // "") | tostring) as $dir
      | if ($dir | length) > 0 then
          ($dir | sub("/+$"; "") | split("/") | last // "Antigravity")
        else
          "Antigravity"
        end
    end
  | if (. | length) > 60 then (.[0:59] + "…") else . end
' 2>/dev/null)

if [ -z "$TITLE" ]; then
  printf '%s\n' "Antigravity"
else
  printf '%s\n' "$TITLE"
fi

exit 0
