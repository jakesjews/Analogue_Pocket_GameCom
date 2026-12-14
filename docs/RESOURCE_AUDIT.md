# FPGA resource use

The direct-memory change freed **5,387 ALMs** for four additional M10K blocks. Both fits used Quartus Prime Lite 18.1 Build 625, Cyclone V 5CEBA4F23C8, seed 2 and the same constraints.

| Fitter result | 0.3.3 | Low IRAM in block RAM |
| --- | ---: | ---: |
| ALMs used out of 18,480 | 16,809 (91%) | 11,422 (62%) |
| ALMs free | 1,671 | 7,058 |
| Combinational ALUTs for logic | 23,794 | 17,636 |
| Registers | 5,837 | 4,882 |
| M10Ks used out of 308 | 169 (55%) | 173 (56%) |
| Block memory bits | 1,320,960 | 1,325,056 |
| MLAB memory bits | 0 | 0 |
| DSP blocks | 0 | 0 |

The fitter attributes about 9,787 ALMs to the CPU including its child modules, down from 15,112. Most of the savings came from removing replicated address selection and write logic around a small memory.

## Direct CPU memory

In 0.3.3 the SM8521 kept the 128 bytes at 0080h–00FFh in 1,024 flip-flops. Seven operand reads, the memory bus and the save-state interface each selected a byte. The array also accepted up to three writes in one CPU cycle.

The widest instruction reads two words, so four byte ports suffice. The decoder selects the indirect or target address only for the instructions that use it. The memory bus and paused Memories reads share the first port with execution. General registers and peripheral registers still supply their live values.

Each port has a 128 × 8 M10K copy. The system clock between phi0 and phi1 reads the addressed bytes. A shared write queue updates all four copies in order, forwarding data on a simultaneous read of the same address. A word uses two clocks. DIV writes the remainder on a third clock during its existing stall, preserving the result when addresses overlap.

Cold reset clears the window and seeds SYSFLAG during the first 128 system clocks of CPU warm-up. Warm reset preserves it. The save-state layout and CPU clock enables are unchanged.

Quartus Analysis & Synthesis reported 23,802 combinational ALUTs for 0.3.3, 20,888 after sharing the read ports and 17,645 after moving the array into block RAM. The [validation record](VALIDATION.md#low-iram-comparison-with-033) covers the behavior checks.

## Block RAM

| Storage | M10Ks |
| --- | ---: |
| Cartridge ROM cache, 16,384 × 25 bits (valid, 8-bit tag, 16-bit data) | 50 |
| Three 32K × 3-bit video framebuffers | 36 |
| 32 KB Memories staging buffer | 32 |
| Two 8 KB video RAM banks | 16 |
| 8 KB console save RAM | 8 |
| Banked CPU general registers, eight lanes | 8 |
| Cartridge loading FIFO | 6 |
| BIOS loading FIFO | 5 |
| Power-off logo ROM | 4 |
| Direct CPU memory, four 128 × 8 copies | 4 |
| APF data table | 2 |
| 1 KB CPU internal RAM | 1 |
| Board I/O RAM | 1 |

The 256 KB BIOS is in the Pocket's SRAM and cartridge data is in PSRAM. Neither is replicated into flip-flops.

## Register arrays

`scripts/audit_registers.tcl` counts the remaining arrays in the fitted design. The Fitter RAM Summary lists each of the four `g_direct` memories as a 128 × 8 simple dual-port RAM.

- The old `iram_lo_shadow_q` count dropped from 1,024 to zero. The queue uses 48 registers, the clear counter uses eight and write forwarding uses 12. The 100 timing nodes matching `g_direct*.mem*` are the M10K port registers.
- The two sound waveform tables and the active general-register shadow each use 128 registers for parallel access.
- The project defines `SYNTHESIS` and sets `ENABLE_CHEATS=0`, so the debug-only mirrors and cheat engine use no registers.
