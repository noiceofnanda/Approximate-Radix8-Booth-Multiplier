#!/usr/bin/env python3
"""
image_to_hex.py  —  Convert any image to 256×256 COE hex format
for the 16-bit approximate Booth multiplier image processor.

Pixel encoding: signed Q8.8 = (grey_value - 128) * 256
  Range: grey=0   → Q8 = -32768 = 0x8000
         grey=128 → Q8 =       0 = 0x0000
         grey=255 → Q8 = +32512  = 0x7F00
  Stored as 16-bit signed two's complement hex (4 chars).

Usage:
    python3 image_to_hex.py input.png output.hex [--show]
    python3 image_to_hex.py input.jpg output.hex
    python3 image_to_hex.py input.tif output.hex  # works for Lena.tif

Output format: plain hex file, one 4-digit hex value per line (65536 lines).
Also prints image statistics (mean, std, min, max).
"""
import sys, argparse
try:
    from PIL import Image
    import numpy as np
except ImportError:
    print("Install: pip install Pillow numpy")
    sys.exit(1)

def image_to_hex(input_file, output_file, show_stats=True):
    # Load and convert to 8-bit greyscale 256×256
    img = Image.open(input_file).convert("L")
    if img.size != (256, 256):
        img = img.resize((256, 256), Image.LANCZOS)
        print(f"Resized to 256×256")
    
    pixels = np.array(img, dtype=np.int32)  # shape (256,256), range [0,255]
    
    # Statistics on original image
    mean_val = pixels.mean()
    std_val  = pixels.std()
    min_val  = pixels.min()
    max_val  = pixels.max()
    
    if show_stats:
        print(f"Input image statistics:")
        print(f"  Mean:  {mean_val:.2f}")
        print(f"  Std:   {std_val:.2f}")
        print(f"  Min:   {min_val}")
        print(f"  Max:   {max_val}")
        print(f"  Dynamic range used: {max_val-min_val} / 255 = {(max_val-min_val)/255*100:.1f}%")
    
    # Encode as signed Q8.8: p16 = (pixel - 128) * 256
    p16 = (pixels.astype(np.int32) - 128) * 256  # range [-32768, 32512]
    # Clamp to signed 16-bit (should already fit)
    p16 = np.clip(p16, -32768, 32767).astype(np.int16)
    
    # Write hex file (one value per line, 4-digit hex, two's complement)
    flat = p16.flatten()
    with open(output_file, "w") as f:
        for v in flat:
            # Two's complement 16-bit unsigned hex
            f.write(f"{v & 0xFFFF:04x}\n")
    
    print(f"Written {len(flat)} pixels to {output_file}")
    print(f"Q8.8 encoding: pixel 128 → 0x0000, pixel 0 → 0x8000, pixel 255 → 0x7F00")
    return mean_val, std_val, min_val, max_val

if __name__ == "__main__":
    image_to_hex('1.jpg', 'i1.hex', True)
    image_to_hex('3.jpg', 'i2.hex', True)
    image_to_hex('4.jpg', 'i3.hex', True)
    image_to_hex('5.jpg', 'i4.hex', True)
    image_to_hex('6.jpg', 'i5.hex', True)
    image_to_hex('7.jpg', 'i6.hex', True)