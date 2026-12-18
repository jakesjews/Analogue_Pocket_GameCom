# Validation record

This file records checks that were actually run, not intended capabilities.

## On a Pocket

The core is used on a Pocket from the SD card and works well there. No itemized hardware checklist is kept.

On 2026-10-21, two Pockets running 0.3.1 both timed out searching in Mortal Kombat Trilogy. The same Analogue cable worked with the Game Boy core in GB/C mode. The package still set `cartridge_adapter: -1`, disabling the power rail shared by the cartridge slot and link port. Version 0.3.2 changes this to `0` and adds a packaging guard; it reuses the unchanged 0.3.1 bitstream. Both cards were updated and verified, and the user confirmed that both games then reached "SUCCESS" before reporting a communication error and ending two-player mode. The simulated cable bypasses this power rail, so the earlier simulation could not detect the configuration error.

Version 0.3.3 corrects the P3 handshake mapping. Both SD cards were updated, read back against the built bitstream's SHA-256 and safely ejected. The user then confirmed that Mortal Kombat Trilogy two-player mode works between the two Pockets with the same Analogue cable in GB/C mode.

JTAG loading is the exception: openFPGALoader found the USB-Blaster (`09fb:6001`) and the Cyclone V (`5CE*A4`, IDCODE `02b050dd`, IR length 10) and loaded the RBF, but the image froze and the Pocket's log then showed an unresponsive core. Pressing A, as Analogue's procedure describes, did not continue setup.

## Simulation benches

All eleven benches in the [build instructions](BUILDING.md#simulation) passed with Verilator 5.054 on 2026-12-18 for 0.3.4. The separate Mortal Kombat Trilogy ROM test below was last run for 0.3.3. `setup_tb` runs the real `core_top` and `core_bridge_cmd` with the PLL and data-table RAM modeled.

- `rom_tb`, cartridge loading and reads:
  - Two bursts totaling 1200 words cross the loader FIFO's wrap boundary into the PSRAM pin model without overflow and read back byte by byte, in both cartridge slots.
  - 3000 random-address reads with random gaps and sequential streams at and above CPU bus speed match the loaded pattern. Each address is presented one clock before readiness is checked, as the CPU does.
  - With every halfword cached, 3000 random reads wait 0 clocks, and so do reads after a Memories-style pause. A first-touch sequential stream of 1200 reads at CPU bus speed waits 7 clocks.
  - Reads during the post-reset sweep are served from PSRAM, and data reloaded over cached addresses is never returned stale, during or after the sweep.
- `bios_tb`: the SRAM model delays reads by 55 ns and checks write pulse widths. Two bursts cross the loader FIFO wrap, and 4804 byte reads, including the final BIOS word, match.
- `io_tb`:
  - The final NVRAM word is accessed from both ports in all four byte lanes.
  - Face buttons, touch movement and presses, cursor clamping through the thirteenth column, the right stick, and menu input suppression.
  - A face button produces a Power press only while the Game.com is stopped.
  - The I2S receiver reconstructs signed `1234` from offset-binary `9234`.
- `state_tb`: all 26,880 machine-state bytes round-trip through the APF staging buffer. Invalid headers and truncated transfers are rejected before any machine memory is written. A capture and a restore requested during reset are both answered with an error and never pause the machine, and a blob written during reset restores afterwards.
- `rtc_tb`: seeding from the host value, second-to-year carries, 29 February in a leap year and 28 February otherwise, and 2099 rolling to 2000.
- `setup_tb`:
  - Cartridge, BIOS and save requests are accepted or refused by slot and size, followed by the ready notification and the host reset commands.
  - Memories commands `00A0` and `00A4` sent while the host holds reset return result 3 instead of stalling the command handler.
  - Command `00B8` with the grayscale bit returns `444D` and selects the gray palette; a color mode releases it.
  - The Core Settings options are written as the Pocket writes them, byte-swapped. The palette is set, read back and restored, Power and Sound reach the key matrix, Cold Reset resets the machine and Eject Cartridge 2 ejects. A value of `0x01000000` (raw bit 0 set) triggers nothing.
- `iram_tb` compares all 128 bytes at 0080h–00FFh through the CPU save-state interface after cold reset, restore, instruction execution, warm reset and another cold reset. Its SM8521 program covers odd and wrapping word addresses, word addition, masked moves, indirect and bus accesses, and DIV with separate and overlapping source and destination.
- `dma_tb` compares all 8,192 destination bytes against an independent pixel model in 82 transfers.
  - Compound cases cover both VRAM pages, all 16 source and destination alignments, transparent pixels with a reversed palette, reverse X, single pixels, delayed ROM, the slower divider and all three non-ROM directions. Overwrite cases include aligned prefetch and partial writes.
  - The aligned 200 × 8 compound transfer with ready ROM took 1,600 beats. The same assertion failed at 2,400 beats with the previous RTL. The suite exercised 1,160 initial-read wait beats, 1,800 next-byte wait beats and 120 prefetch wait beats.
- `link_tb`: two link transports on clocks 200 ppm apart, joined as by a cable. Unplugged, the port reads idle. Plugged in, both sides link in 127 µs, all four handshake states map P3.0 to the peer's P3.2 and P3.1 to the peer's P3.3, and 64 random bytes each way at 11,161 baud arrive intact while both sides send at once; every serial edge arrives between 11.26 and 27.24 µs late. Unplugging mid-stream returns the port to idle in 258 µs. Random noise with 50 ns to 2 µs between edges and a 512 kHz Game Boy Color stream are both rejected for milliseconds, and plugging back in relinks. Through a cable whose rising edges arrive 600 ns late and falling edges 150 ns late, with 40 ns of ringing on every edge, the link comes up and holds, and 16 bytes each way arrive intact.
- `serial_tb`: two complete Game.coms, each running a small SM8521 program through the real CPU, board and UART, joined through two link transports. One asserts P3.0, waits for P3.2, sends 256 bytes at 11,161 baud, the BIOS's fastest link setting, and reads back each echo; the other waits for P3.2, asserts P3.0, echoes every byte and halts when P3.3 drops. Both halt with all 256 bytes correct in each direction and no parity, framing or overrun status.
- `serial_tb +MKT_ROM=file`: loads the user-supplied Mortal Kombat Trilogy (USA) ROM and initializes both CPUs at its character-selection handshake at 714Eh, with the stack, bank 23, two-player role and already-drawn selection markers set. The routine raises P3.0 and waits for P3.2. With the old mapping, both CPUs remained in the waiting loop after 2 ms and read P3=F9h (the peer appeared on bit 3). With the corrected mapping, both reached 7174h by 238.4 µs from simulation start. This is a focused test of unmodified cartridge instructions, not a full-game boot or playthrough.
- `video_cadence_tb`: every native frame is numbered and every pixel carries its frame and coordinates, so mixed frames, wrong pixel order and incomplete 200 × 160 images are rejected.
  - In one second after warm-up, all 76 native frames are captured and all 60 output frames are new, with none repeated. The displayed frame number advances by one 45 times and by two 15 times.
  - Pausing and resuming the source recovers with no repeated frames after settling.
  - A presentation forced during output blanking in the same clock as a completed capture exercises the simultaneous handoff, and the three buffer roles stay distinct on every clock.
  - Both relative phases of the 20 and 30 MHz clocks pass.

## Sonic Jam timing

On 2026-12-14 a local harness replayed standing jumps as Sonic in Sonic Jam's Sonic 3 from the same checkpoint. Each jump ran from the first ball pose to the first standing pose, eight game updates. The RTL times use display page changes. The [four jumps on a Game.com](https://youtu.be/Nhh7O9WQw8M?t=515) are estimates from 29.97 fps footage with LCD ghosting.

| Measurement | Separate reads | Overlapped reads | Filmed handheld |
| --- | ---: | ---: | ---: |
| First pose, four jumps with ready ROM | 208–209 ms | 199–201 ms | ~190–210 ms |
| Mean jump, four jumps with ready ROM | 1.149 s | 1.072 s | ~1.03 s |
| First jump with Pocket SRAM and PSRAM models | 1.152 s | 1.074 s | ~1.00–1.07 s across four jumps |
| Game updates per second during repeated jumps | 6.99 | 7.56 | ~7.6–7.8 |

The last row uses page changes from the first ball pose through the fourth landing in simulation. In the footage, three clouds tracked relative to the screen from about 514.7 to 522.8 seconds moved at roughly 50–52 camera pixels per second. This estimate assumes the two-pixel scroll per update seen in both simulations and about 3.3 camera pixels per LCD pixel. Camera motion, different gaps between jumps and slow LCD transitions limit precision.

The long first pose coincided with 3,018 interrupt entries during the jump sound, compared with 27 in a typical later pose. Sound off silenced the output but left the interrupt load and jump length essentially unchanged. Both versions produced the same opening tone near 428 Hz, consistent with the [Pocket Pro recording](https://youtu.be/xFFjLFzwqaY?t=124). The change only overlaps [compound DMA reads](PORT.md#dma-from-cartridge-rom).

The harness restored the input direction registers once before character selection (`P1C=FC`, `P2C=FF`) after the game cleared them. Both runs used the same resulting state. This measures gameplay timing and leaves the cold-start input issue open.

The `0.3.3-dma-test` bitstream was installed on the Pocket SD card and its SHA-256 matched the build manifest on readback. The Pocket figures above come from simulation.

## Low IRAM comparison with 0.3.3

On 2026-12-13 a local Verilator harness drove the modified CPU and the CPU from `a0b0313` with the same inputs. It compared CPU outputs, the PC, register window, bus transactions and selected internal state on every system clock outside reset.

- The BIOS and Sonic Jam run matched over 290,030,866 clocks. All five 2,048-byte CPU snapshots matched. This test used an always-ready ROM on the Game.com board model.
- The full Pocket wrapper with the BIOS and Lights Out loaded passed `boot_tb +MEMORIES +RUN_MS=1200`. It captured and restored a live Memory during boot and checked 75 frames. The CPUs matched throughout the run. A separate run resumed the exported checkpoint, completed another live round trip and checked 25 frames.
- In 32 generated instruction streams, all four copies of the direct window matched the original register array at 95,167 instruction fetches. The two-console serial test also passed with both CPUs compared on each console.

These comparisons check compatibility with 0.3.3 in simulation.

## Full system in simulation

`boot_tb` runs the whole Pocket wrapper with the 55 ns SRAM model, the PSRAM pin model, the external BIOS from MAME's `gamecom` set and blank console memory. These runs predate the Core Settings fix, which changed only registers the bench does not use.

- The BIOS plays the Tiger intro and reaches the organizer menu, with every frame passing the 200 × 160 geometry check.
- Sonic Jam, Lights Out and Resident Evil 2 were each opened from the organizer menu to their copyright screen and started by pressing A. The captured frames are clean.
- Cartridge speed: in the 3 emulated seconds after pressing A, a cartridge read was not ready in 0.25% of non-halted CPU cycles in Sonic Jam, 0.61% in Lights Out and 0.39% in Resident Evil 2. These figures count the cache's one-clock lookup, which does not delay the CPU, so they overstate the waiting. With only a single halfword register in front of PSRAM the same scenes waited 5.50%, 15.70% and 13.49%.
- Memories: during Lights Out, a capture and a restore through the APF bridge restored the PC, both 8 KB VRAM banks and the 8 KB console RAM, compared while the machine was still paused. The game then continued with all frame checks passing.

`link_game_tb` runs two whole Pockets with the same BIOS and Mortal Kombat Trilogy, both resumed from a checkpoint at the game's title menu. They are joined through a cable whose rising edges arrive 600 ns late and falling edges 150 ns late, with 40 ns of ringing on every edge, and their clocks are 60 ppm apart. These results used the 0.3.1 handshake mapping and only established that the initial search succeeded.

- One Pocket chooses VS Kombat and the other 1.2 seconds later. The first sends E0 about every 0.1 s while it searches. Once both are searching they trade E0 bytes until one side has received four. That side answers with two 5A bytes, and both screens show "SEARCHING for new kombatant...SUCCESS".
- Every byte arrived with no parity, framing or overrun status. The run stops two and a half seconds after the link is made, before character select.

Not covered:

- Physical link play in other Compete.com games. The hardware confirmation is for Mortal Kombat Trilogy.
- Playing through a game. The runs stop a few seconds after a game starts.
- Waking from STOP in the full system. With blank console memory the BIOS never executed STOP in 3 emulated seconds, at boot or at the organizer menu with Power held for 0.1, 0.6 or 2 seconds, so in simulation the wake path rests on `io_tb` and the upstream STOP-wake logic.

## Build and timing

### Version 0.3.4

Version 0.3.4 uses the same bitstream as `0.3.3-dma-test` (SHA-256 `4bbceafb4b160bfba262b28ffa311f8d92ac1db025fb571c2aa3cadfa2adab7e`). Only the release metadata changed in the ZIP. Cartridge loading still performs a cold reset.

The 2026-12-14 build used Quartus Prime Lite 17.0.2 on Ubuntu with seed 2. The build copy used the older `TIMEQUEST_MULTICORNER_ANALYSIS` spelling. The repository retains the Quartus 18.1 setting.

- The fitter used 11,398 of 18,480 ALMs (62%), 4,882 registers and 173 of 308 RAM blocks.
- All 60 constrained groups passed. Minimum setup, hold and pulse-width slack were 0.786, 0.118 and 0.833 ns respectively.
- ROM request and audio used 3.008 and 1.697 ns of 5 ns. ROM response and boot time used 2.652 and 1.924 ns of 20 ns. There were no illegal or unconstrained clocks. External I/O constraints remain incomplete.

### Low IRAM in block RAM

The 2026-12-13 fit used the same Quartus version, device, seed and constraints as 0.3.3. See the [resource audit](RESOURCE_AUDIT.md) for the comparison.

- All 60 constrained groups passed. The minimum slack was 1.008 ns for setup, 0.121 ns for hold and 0.833 ns for pulse width.
- All four mailbox bounds passed. ROM request and audio used 2.755 and 1.684 ns of 5 ns. ROM response and boot time used 3.159 and 2.270 ns of 20 ns.
- There were no illegal or unconstrained clocks. The counts of unconstrained external ports and paths were unchanged from 0.3.3.

### Version 0.3.3

Version 0.3.3 was built on 2026-10-21 with Quartus Prime Lite 18.1.0 Build 625, device 5CEBA4F23C8. Resource use is in the [resource audit](RESOURCE_AUDIT.md).

- All 60 constrained timing groups pass across the four voltage and temperature models. Minimum slack: setup 0.791 ns, hold 0.119 ns, pulse width 0.833 ns.
- The four mailbox net-delay bounds pass: ROM request address 3.171 ns of 5 ns, audio sample 1.770 ns of 5 ns, ROM data 3.030 ns of 20 ns, boot date and time 3.073 ns of 20 ns.
- Quartus's metastability report finds 135 synchronizer chains, including the link port's SI input and its status bit, and a worst-case design MTBF of at least 1e9 years, with 10.310 ns worst available settling time. It could not calculate an MTBF for about a third of the chains.
- There are no illegal or unconstrained clocks. The link port pins are false paths. The APF bridge, scaler and audio interfaces and some memory hold paths have no external I/O constraints, so passing these checks is not board-level timing sign-off.
- The release zip contains only `Assets/gamecom/common/`, `Cores/jakesjews.GameCom/` and `Platforms/`. Nothing is placed at the SD card root.
