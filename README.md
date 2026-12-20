# Assembly-Based Smart Curtain Control System

An embedded automation system developed on a **PIC16F877A** microcontroller using **Assembly language**, designed for automated curtain positioning and ambient temperature monitoring. Firmware execution and peripheral behavior are verified through **PICSimLab** simulation.

---

## Key Features
- **Light-Based Curtain Automation:** Reads ambient light intensity via an LDR sensor to automatically control curtain positioning using a stepper motor.
- **Temperature Monitoring & Control:** Continuously tracks ambient temperature and triggers control actions based on defined threshold values.
- **Low-Level Firmware:** Written in PIC Assembly for deterministic timing, direct register manipulation, and minimal memory footprint.
- **Simulation Verification:** Hardware-software co-simulation and real-time peripheral testing verified in PICSimLab.

## System Architecture & Tools
| Component / Tool | Role in System |
| :--- | :--- |
| **PIC16F877A** | Main 8-bit microcontroller executing control logic |
| **LDR Sensor** | Ambient light sensing for automated curtain control |
| **Temperature Sensor** | Ambient temperature measurement |
| **Stepper Motor & Driver** | Mechanical positioning of the curtain |
| **MPLAB X IDE** | Assembly development and HEX file generation |
| **PICSimLab** | Real-time microcontroller board and peripheral simulation |

## Repository Structure
- `/firmware` — PIC Assembly source code (`.asm`) and compiled `.hex` file
- `/docs` — Project report and technical documentation (`.pdf`)
- `/images` — PICSimLab simulation screenshots

## How to Run the Simulation
1. Open **PICSimLab** and select the target board configured with **PIC16F877A**.
2. Load the compiled `.hex` file from the `/firmware` directory (`File → Load Hex`).
3. Adjust the LDR and temperature inputs on the virtual board to observe stepper motor and control responses.

## Project Timeline
**November 2025 – January 2026**
