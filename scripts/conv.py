from PIL import Image
import sys
import os

def hex_file_to_image(input_hex, output_png=None, bits=16, size=(126, 126)):
    """
    Convert Vivado hex memory file (one 4-hex-digit value per line) to grayscale PNG.
    
    - Each line: 4 hex digits → 16-bit value (0x0000 to 0xFFFF)
    - Default: Use upper 8 bits for 8-bit grayscale (0-255)
    """
    if not os.path.exists(input_hex):
        print(f"Error: File '{input_hex}' not found!")
        sys.exit(1)

    # Read all pixel values
    pixels = []
    with open(input_hex, 'r') as f:
        for line_num, line in enumerate(f, 1):
            line = line.strip()
            if not line or line.startswith('//') or line.startswith('@'):
                continue  # Skip comments or address lines if any
                
            try:
                # Convert 4-hex-digit string to integer (0-65535)
                val = int(line, 16)
                pixels.append(val)
            except ValueError:
                print(f"Warning: Skipping invalid line {line_num}: {line}")
                continue

    expected_pixels = size[0] * size[1]
    if len(pixels) != expected_pixels:
        print(f"Warning: Expected {expected_pixels} pixels, got {len(pixels)}. Using first {expected_pixels}.")
        pixels = pixels[:expected_pixels]

    # Convert 16-bit to 8-bit grayscale (upper 8 bits is common and clean)
    # Option: val >> 8   or   val & 0xFF   or   val // 257 for better distribution
    gray_values = [val >> 8 for val in pixels]   # Upper 8 bits (recommended)

    # Create image
    img = Image.new('L', size)          # 'L' = 8-bit grayscale
    img.putdata(gray_values)

    if output_png is None:
        base = os.path.splitext(input_hex)[0]
        output_png = f"{base}_reconstructed.png"

    img.save(output_png)
    print(f"✅ Successfully created image: '{output_png}'")
    print(f"   Size     : {size[0]} x {size[1]}")
    print(f"   Pixels   : {len(gray_values)}")
    print(f"   Mode     : 8-bit Grayscale (from 16-bit hex)")

if __name__ == "__main__":

    hex_file_to_image('savitri_256.hex', 'output.png', size=(126, 126))