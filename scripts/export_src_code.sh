#!/bin/bash

OUTPUT_FILE="src_complete_code.txt"

> "$OUTPUT_FILE"

echo "Exporting all source code from src/..."

find src -type f \( -name "*.zig" -o -name "*.hs" -o -name "*.fut" -o -name "*.c" -o -name "*.py" -o -name "*.agda" -o -name "*.lean" -o -name "*.thy" -o -name "*.vpr" -o -name "*.pml" -o -name "*.tla" -o -name "*.cfg" -o -name "*.circom" \) | sort | while read -r file; do
    echo "========================================" >> "$OUTPUT_FILE"
    echo "FILE: $file" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    cat "$file" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
done

echo "Done! Output written to: $OUTPUT_FILE"
echo "Total files exported: $(find src -type f \( -name "*.zig" -o -name "*.hs" -o -name "*.fut" -o -name "*.c" -o -name "*.py" -o -name "*.agda" -o -name "*.lean" -o -name "*.thy" -o -name "*.vpr" -o -name "*.pml" -o -name "*.tla" -o -name "*.cfg" -o -name "*.circom" \) | wc -l)"
