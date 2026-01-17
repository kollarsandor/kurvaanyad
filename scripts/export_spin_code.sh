#!/bin/bash

OUTPUT_FILE="spin_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting spin code from src/verification/spin..."

find src/verification/spin -type f -name "*.pml" | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src/verification/spin -type f -name "*.pml" | wc -l)"
