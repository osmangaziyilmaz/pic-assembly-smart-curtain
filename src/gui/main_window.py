"""
Home Automation System - GUI Application
=========================================
Professional GUI with main menu and improved features.
Threading support for Air Conditioner control.
Tunay Aktug, Alper Ozdemir
"""

import tkinter as tk
from tkinter import ttk, messagebox
import threading
import sys
import os

# Add parent directory to path for imports
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from api.home_automation_api import (
    AirConditionerSystemConnection,
    CurtainControlSystemConnection,
    HomeAutomationSystemConnection
)


class HomeAutomationGUI:
    """GUI Application for Home Automation System"""
    
    def __init__(self, root):
        # Store reference to the root Tkinter window
        self.root = root
        
        # Configure main window properties
        self.root.title("Home Automation System")
        self.root.geometry("900x700")  # Set window size (width x height)
        self.root.resizable(False, False)  # Disable window resizing
        
        # Connection objects for both boards
        # These will be initialized when user clicks connect
        self.ac_connection = None  # Air Conditioner board (Board 1)
        self.curtain_connection = None  # Curtain Control board (Board 2)
        
        # COM port and baud rate settings stored as Tkinter variables
        # These are bound to UI spinbox widgets for easy modification
        self.ac_port = tk.IntVar(value=10)  # Default COM10 for AC board
        self.ac_baud = tk.IntVar(value=9600)  # Default 9600 baud for AC
        self.curtain_port = tk.IntVar(value=11)  # Default COM11 for curtain board
        self.curtain_baud = tk.IntVar(value=9600)  # Default 9600 baud for curtain
        
        # Track which view is currently displayed (main_menu, ac_panel, curtain_panel)
        self.current_view = None
        
        # Initialize the application by showing the main menu
        self.show_main_menu()
        
    def clear_window(self):
        """Clear all widgets from window"""
        # Iterate through all child widgets of the root window and destroy them
        # This is necessary when switching between different views (menu, AC panel, curtain panel)
        for widget in self.root.winfo_children():
            widget.destroy()  # Remove widget from window
    
    def show_main_menu(self):
        """Show main menu"""
        # Clear any existing content from the window
        self.clear_window()
        
        # Update current view tracker
        self.current_view = "main_menu"
        
        # Title bar
        title_frame = tk.Frame(self.root, bg="#2c3e50", height=80)
        title_frame.pack(fill=tk.X)
        title_frame.pack_propagate(False)
        
        tk.Label(
            title_frame,
            text="🏠 Home Automation Control System",
            font=("Arial", 20, "bold"),
            bg="#2c3e50",
            fg="white"
        ).pack(pady=25)
        
        # Main menu container
        menu_container = tk.Frame(self.root, bg="#ecf0f1")
        menu_container.pack(fill=tk.BOTH, expand=True, padx=40, pady=40)
        
        tk.Label(
            menu_container,
            text="Select a Board to Control:",
            font=("Arial", 16, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50"
        ).pack(pady=20)
        
        # Air Conditioner button
        ac_btn = tk.Button(
            menu_container,
            text="🌡️ Air Conditioner System\n(Board 1)",
            command=self.show_ac_panel,
            bg="#3498db",
            fg="white",
            font=("Arial", 14, "bold"),
            width=30,
            height=4,
            cursor="hand2"
        )
        ac_btn.pack(pady=15)
        
        # Curtain Control button
        curtain_btn = tk.Button(
            menu_container,
            text="🪟 Curtain Control System\n(Board 2)",
            command=self.show_curtain_panel,
            bg="#27ae60",
            fg="white",
            font=("Arial", 14, "bold"),
            width=30,
            height=4,
            cursor="hand2"
        )
        curtain_btn.pack(pady=15)
        
        # Exit button
        exit_btn = tk.Button(
            menu_container,
            text="❌ Exit",
            command=self.exit_app,
            bg="#e74c3c",
            fg="white",
            font=("Arial", 12, "bold"),
            width=15,
            height=2,
            cursor="hand2"
        )
        exit_btn.pack(pady=30)
        
    def show_ac_panel(self):
        """Show Air Conditioner control panel"""
        self.clear_window()
        self.current_view = "ac_panel"
        
        # Title bar with back button
        title_frame = tk.Frame(self.root, bg="#2c3e50", height=70)
        title_frame.pack(fill=tk.X)
        title_frame.pack_propagate(False)
        
        # Back button
        back_btn = tk.Button(
            title_frame,
            text="← Back",
            command=self.show_main_menu,
            bg="#34495e",
            fg="white",
            font=("Arial", 10, "bold"),
            cursor="hand2"
        )
        back_btn.place(x=10, y=20)
        
        tk.Label(
            title_frame,
            text="🌡️ Air Conditioner Control (Board 1)",
            font=("Arial", 18, "bold"),
            bg="#2c3e50",
            fg="white"
        ).pack(pady=20)
        
        # Main panel
        main_frame = tk.Frame(self.root, bg="#ecf0f1")
        main_frame.pack(fill=tk.BOTH, expand=True, padx=20, pady=20)
        
        # Connection settings frame
        settings_frame = tk.LabelFrame(
            main_frame,
            text="Connection Settings",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        settings_frame.pack(fill=tk.X, pady=(0, 15))
        
        settings_grid = tk.Frame(settings_frame, bg="#ecf0f1")
        settings_grid.pack()
        
        # COM Port
        tk.Label(
            settings_grid,
            text="Connection Port:",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).grid(row=0, column=0, sticky=tk.W, padx=10, pady=5)
        
        tk.Spinbox(
            settings_grid,
            from_=1,
            to=50,
            textvariable=self.ac_port,
            width=8,
            font=("Arial", 10)
        ).grid(row=0, column=1, padx=10, pady=5)
        
        tk.Label(
            settings_grid,
            text="(COM Port)",
            font=("Arial", 9),
            bg="#ecf0f1",
            fg="#7f8c8d"
        ).grid(row=0, column=2, sticky=tk.W, padx=5)
        
        # Baud Rate
        tk.Label(
            settings_grid,
            text="Connection Baudrate:",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).grid(row=1, column=0, sticky=tk.W, padx=10, pady=5)
        
        tk.Spinbox(
            settings_grid,
            from_=300,
            to=115200,
            textvariable=self.ac_baud,
            width=8,
            font=("Arial", 10),
            values=(9600, 19200, 38400, 57600, 115200)
        ).grid(row=1, column=1, padx=10, pady=5)
        
        tk.Label(
            settings_grid,
            text="(baud)",
            font=("Arial", 9),
            bg="#ecf0f1",
            fg="#7f8c8d"
        ).grid(row=1, column=2, sticky=tk.W, padx=5)
        
        # Connection status and buttons
        conn_frame = tk.LabelFrame(
            main_frame,
            text="Connection Status",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        conn_frame.pack(fill=tk.X, pady=(0, 15))
        
        status_row = tk.Frame(conn_frame, bg="#ecf0f1")
        status_row.pack(fill=tk.X, pady=5)
        
        tk.Label(
            status_row,
            text="Status:",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).pack(side=tk.LEFT, padx=10)
        
        self.ac_status_label = tk.Label(
            status_row,
            text="● DISCONNECTED",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#e74c3c"
        )
        self.ac_status_label.pack(side=tk.LEFT)
        
        btn_row = tk.Frame(conn_frame, bg="#ecf0f1")
        btn_row.pack(pady=10)
        
        self.ac_connect_btn = tk.Button(
            btn_row,
            text="🔌 Connect",
            command=self.connect_ac,
            bg="#27ae60",
            fg="white",
            font=("Arial", 11, "bold"),
            width=15,
            height=2,
            cursor="hand2"
        )
        self.ac_connect_btn.pack(side=tk.LEFT, padx=10)
        
        self.ac_disconnect_btn = tk.Button(
            btn_row,
            text="⏹ Disconnect",
            command=self.disconnect_ac,
            bg="#e74c3c",
            fg="white",
            font=("Arial", 11, "bold"),
            width=15,
            height=2,
            state=tk.DISABLED,
            cursor="hand2"
        )
        self.ac_disconnect_btn.pack(side=tk.LEFT, padx=10)
        
        # Data display
        data_frame = tk.LabelFrame(
            main_frame,
            text="Current Values",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        data_frame.pack(fill=tk.X, pady=(0, 15))
        
        data_grid = tk.Frame(data_frame, bg="#ecf0f1")
        data_grid.pack(pady=5)
        
        # Desired Temperature
        tk.Label(
            data_grid,
            text="Desired Temperature:",
            font=("Arial", 11),
            bg="#ecf0f1"
        ).grid(row=0, column=0, sticky=tk.W, padx=15, pady=8)
        
        self.ac_desired_label = tk.Label(
            data_grid,
            text="-- °C",
            font=("Arial", 16, "bold"),
            bg="#ecf0f1",
            fg="#e67e22"
        )
        self.ac_desired_label.grid(row=0, column=1, sticky=tk.W, padx=15)
        
        # Ambient Temperature
        tk.Label(
            data_grid,
            text="Ambient Temperature:",
            font=("Arial", 11),
            bg="#ecf0f1"
        ).grid(row=1, column=0, sticky=tk.W, padx=15, pady=8)
        
        self.ac_ambient_label = tk.Label(
            data_grid,
            text="-- °C",
            font=("Arial", 16, "bold"),
            bg="#ecf0f1",
            fg="#3498db"
        )
        self.ac_ambient_label.grid(row=1, column=1, sticky=tk.W, padx=15)
        
        # Fan Speed
        tk.Label(
            data_grid,
            text="Fan Speed:",
            font=("Arial", 11),
            bg="#ecf0f1"
        ).grid(row=2, column=0, sticky=tk.W, padx=15, pady=8)
        
        self.ac_fan_label = tk.Label(
            data_grid,
            text="-- RPS",
            font=("Arial", 16, "bold"),
            bg="#ecf0f1",
            fg="#9b59b6"
        )
        self.ac_fan_label.grid(row=2, column=1, sticky=tk.W, padx=15)
        
        # Control frame
        control_frame = tk.LabelFrame(
            main_frame,
            text="Set Temperature",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        control_frame.pack(fill=tk.X, pady=(0, 10))
        
        tk.Label(
            control_frame,
            text="Enter Temperature (10.0 - 49.9 °C):",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).pack(pady=5)
        
        input_row = tk.Frame(control_frame, bg="#ecf0f1")
        input_row.pack(pady=10)
        
        self.ac_temp_entry = tk.Entry(
            input_row,
            font=("Arial", 14),
            width=12,
            justify=tk.CENTER
        )
        self.ac_temp_entry.pack(side=tk.LEFT, padx=10)
        
        tk.Button(
            input_row,
            text="🌡️ Set Temperature",
            command=self.set_ac_temperature,
            bg="#3498db",
            fg="white",
            font=("Arial", 11, "bold"),
            width=18,
            height=2,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=10)
        
        tk.Button(
            input_row,
            text="🔄 Refresh",
            command=self.refresh_ac,
            bg="#95a5a6",
            fg="white",
            font=("Arial", 11, "bold"),
            width=12,
            height=2,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=10)
    
    def show_curtain_panel(self):
        """Show Curtain Control panel"""
        self.clear_window()
        self.current_view = "curtain_panel"
        
        # Title bar with back button
        title_frame = tk.Frame(self.root, bg="#2c3e50", height=70)
        title_frame.pack(fill=tk.X)
        title_frame.pack_propagate(False)
        
        # Back button
        back_btn = tk.Button(
            title_frame,
            text="← Back",
            command=self.show_main_menu,
            bg="#34495e",
            fg="white",
            font=("Arial", 10, "bold"),
            cursor="hand2"
        )
        back_btn.place(x=10, y=20)
        
        tk.Label(
            title_frame,
            text="🪟 Curtain Control System (Board 2)",
            font=("Arial", 18, "bold"),
            bg="#2c3e50",
            fg="white"
        ).pack(pady=20)
        
        # Main panel
        main_frame = tk.Frame(self.root, bg="#ecf0f1")
        main_frame.pack(fill=tk.BOTH, expand=True, padx=20, pady=20)
        
        # Connection settings frame
        settings_frame = tk.LabelFrame(
            main_frame,
            text="Connection Settings",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        settings_frame.pack(fill=tk.X, pady=(0, 15))
        
        settings_grid = tk.Frame(settings_frame, bg="#ecf0f1")
        settings_grid.pack()
        
        # COM Port
        tk.Label(
            settings_grid,
            text="Connection Port:",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).grid(row=0, column=0, sticky=tk.W, padx=10, pady=5)
        
        tk.Spinbox(
            settings_grid,
            from_=1,
            to=50,
            textvariable=self.curtain_port,
            width=8,
            font=("Arial", 10)
        ).grid(row=0, column=1, padx=10, pady=5)
        
        tk.Label(
            settings_grid,
            text="(COM Port)",
            font=("Arial", 9),
            bg="#ecf0f1",
            fg="#7f8c8d"
        ).grid(row=0, column=2, sticky=tk.W, padx=5)
        
        # Baud Rate
        tk.Label(
            settings_grid,
            text="Connection Baudrate:",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).grid(row=1, column=0, sticky=tk.W, padx=10, pady=5)
        
        tk.Spinbox(
            settings_grid,
            from_=300,
            to=115200,
            textvariable=self.curtain_baud,
            width=8,
            font=("Arial", 10),
            values=(9600, 19200, 38400, 57600, 115200)
        ).grid(row=1, column=1, padx=10, pady=5)
        
        tk.Label(
            settings_grid,
            text="(baud)",
            font=("Arial", 9),
            bg="#ecf0f1",
            fg="#7f8c8d"
        ).grid(row=1, column=2, sticky=tk.W, padx=5)
        
        # Connection status and buttons
        conn_frame = tk.LabelFrame(
            main_frame,
            text="Connection Status",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        conn_frame.pack(fill=tk.X, pady=(0, 15))
        
        status_row = tk.Frame(conn_frame, bg="#ecf0f1")
        status_row.pack(fill=tk.X, pady=5)
        
        tk.Label(
            status_row,
            text="Status:",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).pack(side=tk.LEFT, padx=10)
        
        self.curtain_status_label = tk.Label(
            status_row,
            text="● DISCONNECTED",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#e74c3c"
        )
        self.curtain_status_label.pack(side=tk.LEFT)
        
        btn_row = tk.Frame(conn_frame, bg="#ecf0f1")
        btn_row.pack(pady=10)
        
        self.curtain_connect_btn = tk.Button(
            btn_row,
            text="🔌 Connect",
            command=self.connect_curtain,
            bg="#27ae60",
            fg="white",
            font=("Arial", 11, "bold"),
            width=15,
            height=2,
            cursor="hand2"
        )
        self.curtain_connect_btn.pack(side=tk.LEFT, padx=10)
        
        self.curtain_disconnect_btn = tk.Button(
            btn_row,
            text="⏹ Disconnect",
            command=self.disconnect_curtain,
            bg="#e74c3c",
            fg="white",
            font=("Arial", 11, "bold"),
            width=15,
            height=2,
            state=tk.DISABLED,
            cursor="hand2"
        )
        self.curtain_disconnect_btn.pack(side=tk.LEFT, padx=10)
        
        # Data display
        data_frame = tk.LabelFrame(
            main_frame,
            text="Current Values",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        data_frame.pack(fill=tk.X, pady=(0, 15))
        
        data_grid = tk.Frame(data_frame, bg="#ecf0f1")
        data_grid.pack(pady=5)
        
        # Curtain Position
        tk.Label(
            data_grid,
            text="Curtain Position:",
            font=("Arial", 11),
            bg="#ecf0f1"
        ).grid(row=0, column=0, sticky=tk.W, padx=15, pady=8)
        
        self.curtain_pos_label = tk.Label(
            data_grid,
            text="-- %",
            font=("Arial", 16, "bold"),
            bg="#ecf0f1",
            fg="#e67e22"
        )
        self.curtain_pos_label.grid(row=0, column=1, sticky=tk.W, padx=15)
        
        # Light Intensity
        tk.Label(
            data_grid,
            text="Light Intensity:",
            font=("Arial", 11),
            bg="#ecf0f1"
        ).grid(row=1, column=0, sticky=tk.W, padx=15, pady=8)
        
        self.curtain_light_label = tk.Label(
            data_grid,
            text="-- Lux",
            font=("Arial", 16, "bold"),
            bg="#ecf0f1",
            fg="#f39c12"
        )
        self.curtain_light_label.grid(row=1, column=1, sticky=tk.W, padx=15)
        
        # Control frame
        control_frame = tk.LabelFrame(
            main_frame,
            text="Set Curtain Position",
            font=("Arial", 11, "bold"),
            bg="#ecf0f1",
            fg="#2c3e50",
            padx=15,
            pady=10
        )
        control_frame.pack(fill=tk.X, pady=(0, 10))
        
        tk.Label(
            control_frame,
            text="Enter Position (0.0 - 100.0 %):",
            font=("Arial", 10, "bold"),
            bg="#ecf0f1"
        ).pack(pady=5)
        
        input_row = tk.Frame(control_frame, bg="#ecf0f1")
        input_row.pack(pady=10)
        
        self.curtain_pos_entry = tk.Entry(
            input_row,
            font=("Arial", 14),
            width=12,
            justify=tk.CENTER
        )
        self.curtain_pos_entry.pack(side=tk.LEFT, padx=10)
        
        tk.Button(
            input_row,
            text="📍 Set Position",
            command=self.set_curtain_position,
            bg="#3498db",
            fg="white",
            font=("Arial", 11, "bold"),
            width=15,
            height=2,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=10)
        
        tk.Button(
            input_row,
            text="🔄 Refresh",
            command=self.refresh_curtain,
            bg="#95a5a6",
            fg="white",
            font=("Arial", 11, "bold"),
            width=12,
            height=2,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=10)
        
        # Quick buttons
        quick_frame = tk.Frame(control_frame, bg="#ecf0f1")
        quick_frame.pack(pady=10)
        
        tk.Label(
            quick_frame,
            text="Quick Positions:",
            font=("Arial", 10),
            bg="#ecf0f1"
        ).pack(side=tk.LEFT, padx=10)
        
        tk.Button(
            quick_frame,
            text="0% (Closed)",
            command=lambda: self.quick_curtain_set(0),
            bg="#c0392b",
            fg="white",
            font=("Arial", 10, "bold"),
            width=12,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=5)
        
        tk.Button(
            quick_frame,
            text="50% (Half)",
            command=lambda: self.quick_curtain_set(50),
            bg="#f39c12",
            fg="white",
            font=("Arial", 10, "bold"),
            width=12,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=5)
        
        tk.Button(
            quick_frame,
            text="100% (Open)",
            command=lambda: self.quick_curtain_set(100),
            bg="#27ae60",
            fg="white",
            font=("Arial", 10, "bold"),
            width=12,
            cursor="hand2"
        ).pack(side=tk.LEFT, padx=5)
    
    # Air Conditioner methods
    def connect_ac(self):
        """Connect to Air Conditioner board using background thread"""
        port = self.ac_port.get()
        baud = self.ac_baud.get()
        
        # Disable button during connection attempt
        self.ac_connect_btn.config(state=tk.DISABLED)
        self.ac_status_label.config(text="● CONNECTING...", fg="#f39c12")
        
        def do_connect():
            try:
                self.ac_connection = AirConditionerSystemConnection(port, baud)
                success = self.ac_connection.open()
                
                # Schedule UI updates on main thread
                self.root.after(0, lambda: self._handle_ac_connection_result(success, port, baud))
            except Exception as e:
                self.root.after(0, lambda: self._handle_ac_connection_error(str(e)))
        
        # Run connection in background thread
        thread = threading.Thread(target=do_connect, daemon=True)
        thread.start()
    
    def _handle_ac_connection_result(self, success, port, baud):
        """Handle connection result on main thread"""
        if success:
            self.ac_status_label.config(
                text=f"● CONNECTED (COM{port} @ {baud} baud)",
                fg="#27ae60"
            )
            self.ac_disconnect_btn.config(state=tk.NORMAL)
            # Use update() on initial connect to get desired temp from board
            try:
                self.ac_connection.update()
                self._update_ac_display()
            except Exception as e:
                print(f"Initial update error: {e}")
            messagebox.showinfo("Success", f"Connected to Air Conditioner\nCOM{port} @ {baud} baud")
        else:
            self.ac_connect_btn.config(state=tk.NORMAL)
            self.ac_status_label.config(text="● DISCONNECTED", fg="#e74c3c")
            messagebox.showerror(
                "Connection Error",
                f"Failed to connect to COM{port}!\n\n"
                "Make sure:\n"
                "• Port is not in use by another program\n"
                "• RealTerm is closed\n"
                "• PICSimLab UART is configured correctly"
            )
    
    def _handle_ac_connection_error(self, error_msg):
        """Handle connection error on main thread"""
        self.ac_connect_btn.config(state=tk.NORMAL)
        self.ac_status_label.config(text="● DISCONNECTED", fg="#e74c3c")
        messagebox.showerror("Error", f"Connection error:\n{error_msg}")
    
    def _update_ac_display(self):
        """Update AC display values (call from main thread)"""
        if self.ac_connection:
            self.ac_desired_label.config(
                text=f"{self.ac_connection.desiredTemperature:.1f} °C"
            )
            self.ac_ambient_label.config(
                text=f"{self.ac_connection.ambientTemperature:.1f} °C"
            )
            self.ac_fan_label.config(
                text=f"{self.ac_connection.fanSpeed} RPS"
            )
    
    def disconnect_ac(self):
        """Disconnect from Air Conditioner board"""
        if self.ac_connection:
            self.ac_connection.close()
            self.ac_status_label.config(text="● DISCONNECTED", fg="#e74c3c")
            self.ac_connect_btn.config(state=tk.NORMAL)
            self.ac_disconnect_btn.config(state=tk.DISABLED)
            messagebox.showinfo("Info", "Disconnected from Air Conditioner")
    
    def refresh_ac(self):
        """Refresh Air Conditioner values using background thread (bidirectional sync)"""
        if not self.ac_connection or not self.ac_connection.isConnected():
            messagebox.showwarning("Warning", "Not connected to Air Conditioner!")
            return
        
        def do_refresh():
            try:
                # Use full update() to get ALL values from PIC including desired temp
                # This enables bidirectional sync - changes made on PICSimLab will be reflected
                self.ac_connection.update()
                # Schedule UI update on main thread
                self.root.after(0, self._update_ac_display)
            except Exception as e:
                self.root.after(0, lambda: messagebox.showerror("Error", f"Failed to refresh:\n{e}"))
        
        # Run refresh in background thread
        thread = threading.Thread(target=do_refresh, daemon=True)
        thread.start()
    
    def set_ac_temperature(self):
        """Set desired temperature using background thread"""
        if not self.ac_connection or not self.ac_connection.isConnected():
            messagebox.showwarning("Warning", "Not connected to Air Conditioner!")
            return
        
        try:
            temp_str = self.ac_temp_entry.get().strip()
            temp = float(temp_str)
            
            # Validate temperature range (must be between 10.0°C and 49.9°C)
            # This matches the hardware constraints of the PIC microcontroller
            if temp < 10.0 or temp > 49.9:
                messagebox.showerror(
                    "Invalid Temperature",
                    "Temperature must be between 10.0 and 49.9 °C"
                )
                return
            
            # Parse temperature into integer and fractional parts
            # Format to exactly 1 decimal place to avoid floating point errors
            temp_formatted = f"{temp:.1f}"  # e.g., 25.3 -> "25.3"
            parts = temp_formatted.split('.')  # Split by decimal point
            temp_int = int(parts[0])  # Integer part (e.g., 25)
            temp_frac = int(parts[1]) if len(parts) > 1 else 0  # Fractional part (e.g., 3)
            
            # Additional validation for integer part
            # Must be between 10 and 49 (hardware constraint)
            if temp_int < 10 or temp_int > 49:
                messagebox.showerror(
                    "Invalid Temperature",
                    "Integer part must be between 10 and 49"
                )
                return
            
            # Validate and clamp fractional part (must be single digit 0-9)
            if temp_frac < 0 or temp_frac > 9:
                temp_frac = min(9, max(0, temp_frac))  # Clamp to valid range
            
            # Reconstruct the exact temperature value that will be sent to the board
            # This ensures we send exactly what the user expects
            actual_temp = float(temp_int) + float(temp_frac) / 10.0
            
            def do_set_temp():
                try:
                    success = self.ac_connection.setDesiredTemp(actual_temp)
                    
                    def on_result():
                        if success:
                            messagebox.showinfo(
                                "Success",
                                f"Temperature set to {actual_temp:.1f} °C\n"
                                f"(Integer: {temp_int}, Fraction: {temp_frac})\n\n"
                                "Check PICSimLab 7-segment display!"
                            )
                            self.ac_temp_entry.delete(0, tk.END)
                            self._update_ac_display()
                            # Auto refresh after delay
                            self.root.after(500, self.refresh_ac)
                        else:
                            messagebox.showerror("Error", "Failed to set temperature!")
                    
                    self.root.after(0, on_result)
                except Exception as e:
                    self.root.after(0, lambda: messagebox.showerror("Error", f"Set temp error:\n{e}"))
            
            # Run in background thread
            thread = threading.Thread(target=do_set_temp, daemon=True)
            thread.start()
            
        except ValueError:
            messagebox.showerror("Error", "Invalid temperature value!\nPlease enter a number.")
    
    # Curtain Control methods (simplified like example code)
    def connect_curtain(self):
        """Connect to Curtain Control board"""
        if self.curtain_connection is None:
            port = self.curtain_port.get()
            baud = self.curtain_baud.get()
            self.curtain_connection = CurtainControlSystemConnection(port, baud)
        
        if not self.curtain_connection.isConnected():
            port = self.curtain_port.get()
            baud = self.curtain_baud.get()
            
            self.curtain_connection.setComPort(port)
            self.curtain_connection.setBaudRate(baud)
            
            if self.curtain_connection.open():
                self.curtain_status_label.config(
                    text=f"● CONNECTED (COM{port} @ {baud} baud)",
                    fg="#27ae60"
                )
                self.curtain_disconnect_btn.config(state=tk.NORMAL)
                self.curtain_connect_btn.config(state=tk.DISABLED)
                # Initial data update
                self.update_curtain_data()
                # Start auto-update timer for curtain
                self.auto_update_curtain()
                messagebox.showinfo("Success", f"Connected to Curtain Control\nCOM{port} @ {baud} baud")
            else:
                messagebox.showerror(
                    "Connection Error",
                    f"Failed to connect to COM{port}!\n\n"
                    "Make sure:\n"
                    "• Port is not in use by another program\n"
                    "• RealTerm is closed\n"
                    "• PICSimLab UART is configured correctly"
                )
    
    def update_curtain_data(self):
        """Update Curtain Control data from board"""
        if self.curtain_connection and self.curtain_connection.isConnected():
            try:
                self.curtain_connection.update()
                self.curtain_pos_label.config(
                    text=f"{self.curtain_connection.curtainStatus:.1f} %"
                )
                self.curtain_light_label.config(
                    text=f"{self.curtain_connection.lightIntensity:.1f} Lux"
                )
            except Exception as e:
                print(f"Error updating curtain data: {e}")
    
    def disconnect_curtain(self):
        """Disconnect from Curtain Control board"""
        if self.curtain_connection:
            self.curtain_connection.close()
            self.curtain_status_label.config(text="● DISCONNECTED", fg="#e74c3c")
            self.curtain_connect_btn.config(state=tk.NORMAL)
            self.curtain_disconnect_btn.config(state=tk.DISABLED)
            messagebox.showinfo("Info", "Disconnected from Curtain Control")
    
    def refresh_curtain(self):
        """Refresh Curtain Control values manually"""
        if not self.curtain_connection or not self.curtain_connection.isConnected():
            messagebox.showwarning("Warning", "Not connected to Curtain Control!")
            return
        
        try:
            self.curtain_connection.update()
            self.curtain_pos_label.config(
                text=f"{self.curtain_connection.curtainStatus:.1f} %"
            )
            self.curtain_light_label.config(
                text=f"{self.curtain_connection.lightIntensity:.1f} Lux"
            )
        except Exception as e:
            messagebox.showerror("Error", f"Failed to refresh:\n{e}")
    
    def set_curtain_position(self):
        """Set curtain position"""
        if not self.curtain_connection or not self.curtain_connection.isConnected():
            messagebox.showwarning("Warning", "Not connected to Curtain Control!")
            return
        
        try:
            pos = float(self.curtain_pos_entry.get())
            
            if pos < 0 or pos > 100:
                messagebox.showerror("Error", "Position must be between 0 and 100%")
                return
            
            if self.curtain_connection.setCurtainStatus(pos):
                messagebox.showinfo(
                    "Success",
                    f"Curtain position set to {pos:.1f} %\n\n"
                    "Check PICSimLab LCD and motor movement!"
                )
                self.curtain_pos_entry.delete(0, tk.END)
                # Update display after setting
                self.update_curtain_data()
            else:
                messagebox.showerror("Error", "Failed to set curtain position!")
            
        except ValueError:
            messagebox.showerror("Error", "Invalid position value!\nPlease enter a number.")
    
    def quick_curtain_set(self, position):
        """Quick set curtain position"""
        if not self.curtain_connection or not self.curtain_connection.isConnected():
            messagebox.showwarning("Warning", "Not connected to Curtain Control!")
            return
        
        try:
            if self.curtain_connection.setCurtainStatus(float(position)):
                messagebox.showinfo(
                    "Success",
                    f"Curtain set to {position}%\n\n"
                    "Check PICSimLab!"
                )
                # Update display after setting
                self.update_curtain_data()
            else:
                messagebox.showerror("Error", "Failed to set curtain position!")
        except Exception as e:
            messagebox.showerror("Error", f"Quick set error:\n{e}")
    
    def auto_update_curtain(self):
        """Auto-update curtain data every 500ms when connected"""
        if self.current_view == "curtain_panel":
            self.update_curtain_data()
        # Schedule next update
        self.root.after(500, self.auto_update_curtain)
    
    def exit_app(self):
        """Exit application"""
        # Close connections
        if self.ac_connection and self.ac_connection.isConnected():
            self.ac_connection.close()
        if self.curtain_connection and self.curtain_connection.isConnected():
            self.curtain_connection.close()
        
        self.root.destroy()


def main():
    """Main entry point"""
    root = tk.Tk()
    app = HomeAutomationGUI(root)
    root.mainloop()


if __name__ == "__main__":
    main()
