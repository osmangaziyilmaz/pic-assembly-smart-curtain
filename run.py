"""
Home Automation System - Main Entry Point
==========================================
Launch the GUI application
"""

import sys
import os

# Add src directory to path so we can import modules from the src folder
# This ensures that imports like 'from gui.main_window import main' work correctly
sys.path.insert(0, os.path.join(os.path.dirname(__file__), 'src'))

# Import the main function from the GUI module
from gui.main_window import main

# Entry point: Run the main function when this script is executed directly
if __name__ == "__main__":
    main()  # Launch the GUI application
