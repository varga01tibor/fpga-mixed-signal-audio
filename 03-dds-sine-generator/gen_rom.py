# gen_rom.py - Challenge 3, Step 1
# Makes rom_data.mif: the contents of the 1K x 10 sine ROM.
#   D[9:0] = int(511*sin(A*2*pi/1024) + 512)   for A = 0 .. 1023
# The +512 offset makes it offset binary (1..1023), which is what the DAC wants.
# Run it in the project folder:  python3 gen_rom.py

import math

DEPTH = 1024    # number of words  (10-bit address)
WIDTH = 10      # bits per word    (10-bit data for the DAC)

with open("rom_data.mif", "w") as f:
    f.write(f"WIDTH={WIDTH};\n")
    f.write(f"DEPTH={DEPTH};\n\n")
    f.write("ADDRESS_RADIX=UNS;\n")       # addresses written in decimal
    f.write("DATA_RADIX=UNS;\n\n")        # data written in decimal
    f.write("CONTENT BEGIN\n")
    for a in range(DEPTH):
        d = int(511 * math.sin(a * 2 * math.pi / DEPTH) + 512)
        f.write(f"\t{a} : {d};\n")
    f.write("END;\n")

print(f"wrote rom_data.mif ({DEPTH} words x {WIDTH} bits)")
