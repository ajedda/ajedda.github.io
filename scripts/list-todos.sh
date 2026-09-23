#!/bin/bash
# Extract TODOs from draft posts

echo "=== TODOs in Drafts ==="
echo ""

for file in _drafts/*.md; do
    if [ -f "$file" ]; then
        todos=$(grep -n "(TODO)\|<!-- TODO" "$file" 2>/dev/null)
        if [ -n "$todos" ]; then
            echo "📄 $(basename "$file")"
            echo "$todos" | while read line; do
                echo "  Line $line"
            done
            echo ""
        fi
    fi
done
