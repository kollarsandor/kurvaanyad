#!/bin/bash

OUTPUT_FILE="tla_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting TLA+ code from src/verification/tla..."

find src/verification/tla -type f \( -name "*.tla" -o -name "*.cfg" \) | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src/verification/tla -type f \( -name "*.tla" -o -name "*.cfg" \) | wc -l)"
