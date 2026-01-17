#!/bin/bash

OUTPUT_FILE="src_hw_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting hardware acceleration code from src/hw/..."

find src/hw -type f \( -name "*.zig" -o -name "*.hs" -o -name "*.fut" -o -name "*.c" \) | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src/hw -type f \( -name "*.zig" -o -name "*.hs" -o -name "*.fut" -o -name "*.c" \) | wc -l)"
