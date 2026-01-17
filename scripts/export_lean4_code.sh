#!/bin/bash

OUTPUT_FILE="lean4_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting Lean4 code from src/verification/lean4..."

find src/verification/lean4 -type f -name "*.lean" | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src/verification/lean4 -type f -name "*.lean" | wc -l)"
