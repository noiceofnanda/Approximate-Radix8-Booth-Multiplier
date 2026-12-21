# Approximate Radix-8 Booth Multiplier

This project collects the Verilog/Vivado designs, simulation inputs, image-processing examples, and report for a study of exact and approximate signed radix-8 Booth multipliers. The supplied report describes 8-bit and 16-bit implementations and evaluates approximation-width trade-offs, hardware resources, power estimates, and image-processing results.

## Project layout

- `vivado/8-bit-multiplier/LP/` — 8-bit multiplier RTL and simulation sources.
- `vivado/8-bit-image-processing/Booth_multiplier_8/` — 8-bit image-processing project.
- `vivado/16-bit-multiplier/project_2/` — 16-bit multiplier RTL, testbench, and constraints.
- `vivado/16-bit-image-processing/project_1/` — 16-bit multiplier and image/FIR processing sources and simulation inputs.
- `vivado/16-bit-exact-reference/Booth_Multiplier_exact/` — exact/reference encoder and compressor implementation.
- `data/images/`, `data/hex/`, `data/coe/` — supplied image assets and memory/initialization data.
- `scripts/` — MATLAB multiplier model and Python image/hex conversion utilities.
- `docs/report/` — supplied PDF report, its LaTeX source, figures, and result CSVs.
- `docs/presentation/` — supplied presentation exports and schematic PDFs.

Each Vivado project keeps its original `.xpr` and `.srcs` structure so its relative source references remain intact. Transient run outputs, caches, and duplicate ZIP snapshots were not copied; small imported checkpoint files remain where an XPR references them. The original source folder has not been modified.

## Open and run in Vivado

1. Install Xilinx Vivado with support for the project device `xc7z010clg400-1`.
2. Open the desired `.xpr` from its folder under `vivado/`.
3. In the Sources panel, choose the design or simulation top used by that project, then run **Run Synthesis** or **Run Simulation**. Vivado will recreate generated run and cache directories as needed.
4. For image simulations, keep the project as the working directory so the testbench can find the memory files in the project's `.srcs/sim_1/imports/` folders.

The five projects are separate snapshots/variants; use the corresponding report section and testbench rather than assuming they are one unified Vivado project. All five XPR files specify `xc7z010clg400-1`, a Zynq-7000 device; no board part is selected. The report describes the target as Artix-7, which conflicts with the device in the Vivado project files. Confirm the intended FPGA target before comparing or repeating implementation results.

## Report and reproducibility

The report is preserved as supplied in `docs/report/project_report.pdf`, alongside `project_report.tex` and the figures it references. Its resource, power, and image-quality numbers are reported results, not results independently reproduced during this organization. Re-run the relevant Vivado synthesis/simulation and analysis before using those values as current measurements.

The report and scripts reference some images and memory files by short names. Use the project-specific inputs under the relevant `.srcs` tree for Vivado runs; the top-level `data/` copies are for convenience and for the standalone conversion scripts.

## Python utilities

The Python scripts require Pillow; `image_to_hex.py` also requires NumPy. They retain the original script behavior, including hard-coded sample filenames in their `__main__` sections. Run them with the relevant image/data directory as the working directory, or edit the input paths for your own dataset. `conv.py` reconstructs an image from a hex memory file.

## Notes

- Some project/testbench filenames and parameter labels differ between the five snapshots. Check the selected project’s own source and simulation top before running.
- The report source and supplied figures are retained unchanged; this folder is an organized delivery copy, not a technical correction or revalidation of the report.