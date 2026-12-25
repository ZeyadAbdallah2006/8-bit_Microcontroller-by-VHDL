# 8-bit Microcontroller on FPGA

**A microcoded 8-bit microcontroller designed in VHDL and implemented on an FPGA using Intel Quartus II.**

![VHDL](https://img.shields.io/badge/HDL-VHDL-0D9488?style=for-the-badge)
![Quartus II](https://img.shields.io/badge/Tool-Quartus_II-1E293B?style=for-the-badge)
![Architecture](https://img.shields.io/badge/Architecture-8--bit-0D9488?style=for-the-badge)
![ISA](https://img.shields.io/badge/ISA-15_Instructions-1E293B?style=for-the-badge)
![Clock](https://img.shields.io/badge/Clock-50_MHz-0D9488?style=for-the-badge)

---

## Overview

This repository contains an **8-bit microcoded microcontroller** implemented in VHDL for FPGA hardware, together with separate example programs that demonstrate how to use it.

The main `microcontroller_8bit` project is the **standalone processor design**. It provides the processor architecture, instruction set, memory, control unit, and hardware peripherals, but it does not include a preloaded application program.

Two separate example projects demonstrate programs for the processor:

- `red_light_green_light_game` — an example game program.
- `repeat_song` — another example program that demonstrates the buzzer.

Keeping the processor design separate from the example programs makes it easier to understand the hardware independently and to use the microcontroller with other programs.

### Repository Contents

| Project/file | Description |
|---|---|
| `microcontroller_8bit` | Standalone 8-bit microcontroller hardware design. It is the base version and does not contain an application program. |
| `red_light_green_light_game` | Example game program for the microcontroller. |
| `repeat_song` | Another example program for the microcontroller. |

The examples are provided separately from the base microcontroller project.

### Key Highlights

- Custom 8-bit processor architecture.
- Microcoded execution with six T-states per instruction.
- 15 implemented instructions with 4-bit opcodes.
- 8K × 17-bit unified program and data memory.
- Dedicated ALU supporting addition, subtraction, and bitwise AND.
- Conditional and unconditional branching.
- GPIO interface with configurable output masking.
- Integrated buzzer and multiplexed seven-segment display.
- FPGA implementation using Intel Quartus II.
- Functional simulation using Quartus II Waveform Editor.

---

## Features

| Component | Specification |
|---|---|
| Processor architecture | 8-bit |
| Control unit | Microcoded |
| Instruction set | 15 implemented instructions |
| Opcode width | 4 bits |
| Instruction width | 17 bits |
| RAM capacity | 8192 × 17 bits |
| Address bus | 13 bits |
| Data bus | 8 bits |
| ALU operations | ADD, SUB, AND |
| CPU source clock | 50 MHz |
| Clock control | Adjustable clock divider |
| GPIO inputs | 4 push buttons |
| GPIO outputs | 4 LEDs |
| Audio output | Programmable buzzer |
| Display | Four-digit seven-segment display |
| Development environment | Intel Quartus II |
| Hardware description language | VHDL |

---

## Architecture

### 1. Processor Architecture

The microcontroller consists of the following main functional blocks:

- **Program Counter (PC):** Holds the address of the next instruction.
- **Instruction Register (IR):** Stores the opcode of the current instruction.
- **Operand Register (OP):** Stores the instruction operand.
- **Address Register (AR):** Holds the memory address used for data access.
- **Registers A and B:** Two 8-bit general-purpose registers used by the ALU.
- **Arithmetic Logic Unit (ALU):** Performs arithmetic and logical operations.
- **Zero Flag (ZERO_F):** Indicates whether the most recent ALU result was zero.
- **RAM:** Stores both program instructions and data.
- **Microcoded Control Unit:** Generates the control signals required to execute instructions.
- **Peripheral Interface:** Controls GPIO, the buzzer, and the seven-segment display.

### 2. Instruction Execution Cycle

Each instruction is executed through six microcode states, from `T0` to `T5`.

The control unit uses a modulo-6 step counter and combinational decoding logic to generate the required control signals.

| State | Step | Operation | Description |
|:---:|:---:|---|---|
| T0 | `000` | Address Fetch | `PC_OUT`, `AR_IN`: Transfer the PC value to the address register. |
| T1 | `001` | Memory Wait | Idle state to accommodate RAM read latency. |
| T2 | `010` | Instruction Fetch | `RAM_OUT`, `IR_IN`, `OP_IN`: Load the opcode and operand; increment PC using `PC_CE`. |
| T3 | `011` | Decode | Decode the instruction and perform address loading, immediate loading, or branch operations. |
| T4 | `100` | Memory Wait | Idle state for memory access timing. |
| T5 | `101` | Execute | Perform the instruction's memory operation or peripheral update. |

**Execution sequence:**

`T0 → T1 → T2 → T3 → T4 → T5 → T0`

The two idle states accommodate the registered RAM read behavior.

The `HLT` instruction stops the execution sequence by freezing the step counter. The processor remains halted until reset is asserted.

### 3. Instruction Format

Each instruction occupies one 17-bit RAM word.

```text
 16                         4 3      0
┌─────────────────────────────┬────────┐
│       Operand (13 bits)     │ Opcode │
└─────────────────────────────┴────────┘
             13 bits            4 bits
```

The instruction consists of:

- **Bits [16:4]:** 13-bit operand, used as a memory address or immediate value.
- **Bits [3:0]:** 4-bit opcode, identifying the instruction.

For immediate instructions, the relevant lower eight bits of the operand are used.

For memory-address instructions, the full 13-bit operand is used.

### 4. Main Hardware Components

#### Clock Divider

The system receives a 50 MHz input clock.

An adjustable clock divider generates the CPU clock, allowing the processor execution speed to be controlled independently of the source clock.

The CPU frequency is:

\[
f_{CPU} = \frac{50\,MHz}{2 \times Clk\_divider}
\]

The peripherals operate directly from `clk_in`.

#### Arithmetic Logic Unit

The ALU supports three operations:

| Operation | Function |
|---|---|
| ADD | Addition of registers A and B |
| SUB | Subtraction of register B from register A |
| AND | Bitwise logical AND |

The result is stored in the data field of the addressed RAM word.

The ALU also updates the registered `ZERO_F` flag, which is subsequently used by the `JMPZ` instruction.

#### RAM

The memory consists of:

- 8192 addressable words.
- 17 bits per word.
- 13-bit address bus.
- 8-bit data field.

Program instructions and data share the same memory.

The data field occupies bits `[11:4]`, while the opcode occupies bits `[3:0]`.

During data writes, the memory logic updates only bits `[11:4]`, preserving the opcode and the remaining upper operand bits.

#### GPIO Interface

The GPIO interface provides four input and four output signals.

- `CONP` configures the GPIO output mask.
- `REP` reads the push-button inputs and stores their values in RAM.
- `STP` writes the masked RAM data to the GPIO output register.

The resulting output drives the four physical LEDs.

#### Buzzer

The buzzer is controlled through the `TONE` instruction.

A 19-entry half-period lookup table determines the output frequency.

The lower five bits of the instruction operand select the tone:

- `0`: Silence.
- `1–19`: Available tones.

The buzzer generates a square-wave output based on the selected half-period.

#### Seven-Segment Display

The display interface consists of:

- A seven-segment decoder.
- A display register.
- A four-digit multiplexing circuit.

The `DISP` instruction transfers data from RAM into the display register.

The display controller then drives the four-digit seven-segment display.

---

## Inputs and Outputs

| Port | Direction | Width | Active Level | Description |
|---|:---:|:---:|:---:|---|
| `clk_in` | Input | 1 | — | 50 MHz source clock |
| `rst` | Input | 1 | Low | Active-low system reset |
| `btn_in` | Input | 4 | Low | Four push-button inputs |
| `led_out` | Output | 4 | Low | Four LED outputs |
| `buzzer_out` | Output | 1 | — | Programmable buzzer output |
| `seg` | Output | 8 | Low | Seven-segment display lines |
| `dig` | Output | 4 | Low | Digit selection signals |
| `halt_out` | Output | 1 | High | CPU halted indicator |

---

## Instruction Set Architecture (ISA)

The microcontroller implements 15 instructions using a 4-bit opcode.

### Instruction Reference

| Opcode | Mnemonic | Operand | Operation |
|:---:|:---:|:---:|---|
| `0000` | `LDA` | 13-bit address | `A ← RAM[addr][11:4]` |
| `0001` | `LDB` | 13-bit address | `B ← RAM[addr][11:4]` |
| `0010` | `LDIA` | 8-bit immediate | `A ← OP` |
| `0011` | `LDIB` | 8-bit immediate | `B ← OP` |
| `0100` | `ADD` | 13-bit address | `RAM[addr][11:4] ← A + B` |
| `0101` | `SUB` | 13-bit address | `RAM[addr][11:4] ← A − B` |
| `0110` | `SAND` | 13-bit address | `RAM[addr][11:4] ← A AND B` |
| `0111` | `JMP` | 13-bit address | `PC ← addr` |
| `1000` | `JMPZ` | 13-bit address | Jump if `ZERO_F = 1` |
| `1001` | `CONP` | 8-bit immediate | Configure GPIO mask |
| `1010` | `REP` | 13-bit address | Store button inputs in RAM |
| `1011` | `STP` | 13-bit address | Write masked RAM data to GPIO |
| `1100` | — | — | `HLT`: Halt processor |
| `1101` | `TONE` | 8-bit immediate | Set buzzer tone |
| `1110` | `DISP` | 13-bit address | Write RAM data to display |
| `1111` | — | — | Unassigned |

### Instruction Descriptions

**Data Transfer**
- `LDA`: Loads register A from RAM.
- `LDB`: Loads register B from RAM.
- `LDIA`: Loads an immediate value into register A.
- `LDIB`: Loads an immediate value into register B.

**Arithmetic and Logic**
- `ADD`: Adds registers A and B and stores the result in RAM.
- `SUB`: Subtracts register B from register A and stores the result in RAM.
- `SAND`: Performs a bitwise AND operation and stores the result in RAM.

**Program Control**
- `JMP`: Performs an unconditional jump.
- `JMPZ`: Performs a conditional jump when the zero flag is set.
- `HLT`: Stops processor execution until reset.

**Input and Output**
- `CONP`: Configures the GPIO output mask.
- `REP`: Reads the four push buttons into RAM.
- `STP`: Updates the LED output register.
- `TONE`: Selects a buzzer tone.
- `DISP`: Updates the seven-segment display register.

---

## System Operation

The following table summarizes the external behavior of the system.

| State | `rst` | `halt_out` | `led_out` | `buzzer_out` | Display |
|---|:---:|:---:|:---:|:---:|---|
| Reset | 0 | 0 | `1111` | 0 | Blank |
| Running | 1 | 0 | Set by `STP` | Set by `TONE` | Set by `DISP` |
| Halted | 1 | 1 | Last value holds | Last value holds | Last value holds |

**Reset behavior:**

- All LEDs are turned off.
- The buzzer output is disabled.
- The seven-segment display is blanked.
- The processor returns to its initial execution state.

**Halted behavior:**

When the `HLT` instruction is executed, the processor stops advancing through its microcode states.

Previously written peripheral output values remain unchanged.

Note: `rst`, `led_out`, `seg`, and `dig` use active-low signaling.

---

## RTL Schematics

The following screenshots show the synthesized RTL architecture generated by Quartus II.

<details>
<summary><strong>View synthesized RTL schematic sheets (5)</strong></summary>

### RTL Schematic - Sheet 1

![RTL Sheet 1](https://github.com/user-attachments/assets/c60866a3-c7b5-441f-b2c9-64346e14cea4)

### RTL Schematic - Sheet 2

![RTL Sheet 2](https://github.com/user-attachments/assets/458803e6-ae4c-4336-8509-f6ebeec3ff6d)

### RTL Schematic - Sheet 3

![RTL Sheet 3](https://github.com/user-attachments/assets/20f0027c-4e25-4a24-801b-38298358277a)

### RTL Schematic - Sheet 4

![RTL Sheet 4](https://github.com/user-attachments/assets/e3173369-24fe-4d78-a624-01a2fff6f69a)

### RTL Schematic - Sheet 5

![RTL Sheet 5](https://github.com/user-attachments/assets/f9645c3a-26ad-4e15-a939-30083ff30654)

</details>

---

## Getting Started

### Requirements

To build and run this project, you need:

- Intel/Altera Quartus II.
- An FPGA development board.
- A 50 MHz onboard clock.
- Four push buttons.
- Four LEDs.
- A buzzer.
- A four-digit seven-segment display.

**Target FPGA board:** Add your board model here.

### Building the Project

1. Clone the repository:

   ```bash
   git clone https://github.com/[username]/[repository].git
   ```

2. Open the Quartus II project.

3. Select the appropriate FPGA device.

4. Open the Pin Planner and assign the design ports to the corresponding physical FPGA pins.

5. Configure the appropriate I/O standards for your development board.

6. Compile the project.

7. Connect the FPGA board using the USB-Blaster programmer.

8. Download the generated programming file to the FPGA.

9. Assert reset by driving `rst` low, then release it to start program execution.

### Running the Simulation

1. Open or create the Quartus II Vector Waveform File (`.vwf`).
2. Add the required input and output signals.
3. Configure the `clk_in` waveform.
4. Apply the reset sequence.
5. Configure the `btn_in` input transitions.
6. Run the functional simulation.
7. Observe the processor outputs, including:

   - `led_out`
   - `seg`
   - `dig`
   - `buzzer_out`
   - `halt_out`

---

## Writing Programs

The `microcontroller_8bit` project is the **unprogrammed base design**. Its purpose is to provide the processor hardware; it is not intended to represent one particular game or application.

The repository's example programs are kept separately:

- Use `red_light_green_light_game` to explore the Red Light, Green Light example.
- Use `repeat_song` to explore the song-repetition example.

To run a program, use the corresponding example project/source and make sure its instruction words are placed in the processor's RAM initialization in the format expected by the design. The exact RAM initialization location depends on the source file used by that example.

Each memory location contains one 17-bit word:

```text
[16:4] = Operand (13 bits)
[3:0]  = Opcode  (4 bits)
```

When creating another program, encode each instruction according to the processor's ISA and place the resulting words in the RAM initialization used by the program build.

For example, an immediate instruction consists of an 8-bit immediate value and its corresponding 4-bit opcode, placed within the 17-bit instruction word.

Memory addresses must remain within the valid range of `0` to `8191`.

**Important:** The standalone `microcontroller_8bit` design does not come with a game or song preloaded. The two named example projects are separate demonstrations, not built-in applications in the base processor.

---

## Repeat a Song Demo

The `repeat_song` project is an example program that demonstrates how the microcontroller can use its buzzer to play a song repeatedly.

This demo is separate from the standalone `microcontroller_8bit` hardware design. It uses the microcontroller's instruction set and `TONE` peripheral instruction to produce sound.

### What the Demo Shows

- Using the microcontroller to control the buzzer.
- Selecting tones through the `TONE` instruction.
- Running a program that repeats a song.

### Running the Demo

1. Open the `repeat_song` example project in Quartus II.
2. Make sure the example program is loaded into the RAM initialization used by that project.
3. Compile the project and program the FPGA.
4. Release the active-low reset (`rst`) to start execution.
5. Connect the board's buzzer and listen to the repeated song.

**Note:** The song sequence and repetition behavior are defined by the instructions in the `repeat_song` example program.

https://github.com/user-attachments/assets/f286b598-d231-4c0a-ac2b-4758ad7e1905

---

## Pin Assignment

The following table provides the interface signals that must be mapped to the physical FPGA pins.

| Node Name | Direction | Pin Location | I/O Standard |
|---|:---:|:---:|:---:|
| `clk_in` | Input | TBD | TBD |
| `rst` | Input | TBD | TBD |
| `btn_in[3:0]` | Input | TBD | TBD |
| `led_out[3:0]` | Output | TBD | TBD |
| `buzzer_out` | Output | TBD | TBD |
| `seg[7:0]` | Output | TBD | TBD |
| `dig[3:0]` | Output | TBD | TBD |
| `halt_out` | Output | TBD | TBD |

**Important:** Pin locations and I/O standards depend on the target FPGA development board. Refer to the board's reference manual before assigning pins.

---

## Project Objectives and Engineering Concepts

This project demonstrates practical implementation of several fundamental digital design and computer architecture concepts:

- **Processor Design:** Designing an 8-bit datapath and custom instruction set.
- **Microcoded Control:** Implementing instruction execution using a multi-state control sequence.
- **RTL Design:** Describing hardware behavior using synthesizable VHDL.
- **Memory Architecture:** Implementing unified program and data memory.
- **ALU Design:** Building arithmetic and logical processing operations.
- **Control Flow:** Implementing conditional and unconditional branching.
- **FPGA Integration:** Connecting a custom processor to physical peripherals.
- **Digital Interfaces:** Implementing GPIO, buzzer control, and seven-segment display multiplexing.
- **Functional Verification:** Simulating processor behavior using Quartus II waveform tools.

---

## Tools and Technologies

| Technology | Purpose |
|---|---|
| VHDL | Hardware description and RTL implementation |
| Intel Quartus II | FPGA synthesis, compilation, and programming |
| Quartus II VWF | Functional simulation |
| FPGA | Hardware implementation |
| USB-Blaster | FPGA programming interface |

---

## Future Improvements

Potential extensions to the current architecture include:

- Expanding the instruction set with additional ALU operations.
- Introducing a stack pointer and subroutine support.
- Adding interrupts for external events.
- Implementing a dedicated program counter and memory debugging interface.
- Improving memory initialization and program-loading methods.
- Adding automated testbenches for instruction-level verification.
- Supporting additional peripherals and communication interfaces.

---

## Author

**Ziad Abdallah & Sohaib Magde**

FPGA Design | Digital Systems | VHDL | Computer Architecture

