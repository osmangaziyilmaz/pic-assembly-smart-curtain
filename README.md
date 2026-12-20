# Assembly-Based Smart Curtain & Home Automation System

An embedded home automation and smart curtain control system developed on a **PIC16F877A** microcontroller using **Assembly language**, paired with a **Python desktop GUI** over **UART serial communication**. Firmware execution and hardware peripherals are verified through **PICSimLab** simulation.

---

## Key Features
- **Light-Based Curtain Automation:** Reads ambient light intensity via an LDR sensor to automatically control curtain positioning with a stepper motor.
- **Temperature Monitoring & Control:** Tracks ambient temperature and triggers automated control actions based on defined threshold values.
- **Low-Level PIC Assembly Firmware:** Written directly in PIC Assembly for deterministic timing, direct register manipulation, and minimal memory usage.
- **Python GUI & UART Control:** Real-time monitoring and interactive control via a modular Python desktop interface (`pyserial`).
- **Simulation Verification:** Verified end-to-end in **PICSimLab** using virtual serial communication.

## System Architecture & Tools
| Component / Tool | Role in System |
| :--- | :--- |
| **PIC16F877A** | Main 8-bit microcontroller executing Assembly control logic |
| **LDR & Temperature Sensors** | Ambient light and temperature sensing |
| **Stepper Motor & Driver** | Mechanical positioning of the curtain |
| **Python (`pyserial >= 3.5`)** | Serial API and desktop GUI for real-time telemetry and control |
| **MPLAB X IDE** | Assembly development and HEX file generation |
| **PICSimLab** | Real-time microcontroller board and peripheral simulation |

## Repository Structure
```text
pic-assembly-smart-curtain/
├── asm/                        # PIC16F877A Assembly firmware files (Board1 & Board2)
├── src/
│   ├── api/
│   │   └── home_automation_api.py   # UART serial communication API
│   └── gui/
│       └── main_window.py           # Desktop GUI implementation
├── run.py                      # Main application entry point
├── start.bat                   # Windows quick-launch script (uses .venv)
├── requirements.txt            # Python dependencies (pyserial>=3.5)
└── .gitignore
```

## Getting Started

### 1. Firmware & PICSimLab Simulation
1. Open **PICSimLab** and select the target board configured with **PIC16F877A**.
2. Load the compiled `.hex` file from the `/asm` directory (`File -> Load Hex`).
3. Configure the virtual serial port (COM port) in PICSimLab to enable UART communication with the Python GUI.

### 2. Python GUI Setup & Launch
```bash
# Clone the repository
git clone [https://github.com/osmangaziyilmaz/pic-assembly-smart-curtain.git](https://github.com/osmangaziyilmaz/pic-assembly-smart-curtain.git)
cd pic-assembly-smart-curtain

# Create and activate a virtual environment
python -m venv .venv
.venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Launch the GUI
python run.py
```

*(On Windows, once `.venv` is created and dependencies are installed, you can launch the application directly by double-clicking `start.bat`.)*

## Project Timeline
**November 2025 – January 2026**
