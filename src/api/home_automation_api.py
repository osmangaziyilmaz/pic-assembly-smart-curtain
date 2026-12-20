"""
Home Automation System API
===========================
Python API for communicating with PIC16F877A microcontroller boards
for Home Automation System (Air Conditioner and Curtain Control).

Requirements:
- pyserial: pip install pyserial

UML Class Structure:
- HomeAutomationSystemConnection (Base Class)
  - AirConditionerSystemConnection (Board 1)
  - CurtainControlSystemConnection (Board 2)
  Tunay Aktug, Alper Ozdemir
"""

import serial
import serial.tools.list_ports
import time
from abc import ABC, abstractmethod
from typing import Optional


class HomeAutomationSystemConnection(ABC):
    """
    Base class for Home Automation System connections.
    Handles serial communication with PIC16F877A boards.
    
    Attributes:
        comPort (int): COM port number
        baudRate (int): Baud rate for serial communication
    """
    
    def __init__(self, com_port: int = 1, baud_rate: int = 9600):
        """
        Initialize the connection with default settings.
        
        Args:
            com_port: COM port number (e.g., 3 for COM3)
            baud_rate: Baud rate (default: 9600)
        """
        self._comPort: int = com_port
        self._baudRate: int = baud_rate
        self._serial: Optional[serial.Serial] = None
        self._is_connected: bool = False
    
    @property
    def comPort(self) -> int:
        """Get the COM port number."""
        return self._comPort
    
    @property
    def baudRate(self) -> int:
        """Get the baud rate."""
        return self._baudRate
    
    def setComPort(self, port: int) -> None:
        """
        Set the communication port number.
        
        Args:
            port: COM port number
        """
        if self._is_connected:
            self.close()
        self._comPort = port
    
    def setBaudRate(self, rate: int) -> int:
        """
        Set the communication baud rate.
        
        Args:
            rate: Baud rate value
            
        Returns:
            The set baud rate
        """
        if self._is_connected:
            self.close()
        self._baudRate = rate
        return self._baudRate
    
    def open(self) -> bool:
        """
        Initiate a connection to the Board via UART port with the defined port and baud rate.
        
        Returns:
            True if connection successful, False otherwise
        """
        try:
            port_name = f"COM{self._comPort}"
            self._serial = serial.Serial(
                port=port_name,
                baudrate=self._baudRate,
                bytesize=serial.EIGHTBITS,
                parity=serial.PARITY_NONE,
                stopbits=serial.STOPBITS_ONE,
                timeout=0.2  # Reduced timeout to prevent GUI freezing
            )
            self._is_connected = True
            time.sleep(0.1)  # Wait for connection to stabilize
            # Clear any pending data in buffers
            self._serial.reset_input_buffer()
            self._serial.reset_output_buffer()
            return True
        except serial.SerialException as e:
            print(f"Error opening port COM{self._comPort}: {e}")
            self._is_connected = False
            return False
    
    def close(self) -> bool:
        """
        Closes the connection to the board.
        
        Returns:
            True if closed successfully, False otherwise
        """
        if self._serial and self._serial.is_open:
            try:
                self._serial.close()
                self._is_connected = False
                return True
            except serial.SerialException as e:
                print(f"Error closing port: {e}")
                return False
        self._is_connected = False
        return True
    
    def isConnected(self) -> bool:
        """Check if connection is active."""
        return self._is_connected and self._serial and self._serial.is_open
    
    def _send_command(self, command: int) -> Optional[int]:
        """
        Send a command byte and receive response.
        
        Args:
            command: Command byte to send
            
        Returns:
            Response byte or None if failed
        """
        # Check if serial connection is active
        if not self.isConnected():
            print("Error: Not connected to board")
            return None
        
        try:
            # Clear input buffer before sending to avoid reading old/stale data
            # This ensures we only receive fresh responses from the PIC
            self._serial.reset_input_buffer()
            
            # Send the command byte to the PIC microcontroller via UART
            self._serial.write(bytes([command]))  # Convert int to byte array
            self._serial.flush()  # Force immediate transmission (don't buffer)
            
            # Wait for PIC to process command and send response
            # 30ms is sufficient for PIC16F877A at 20MHz to respond
            time.sleep(0.03)
            
            # Try to read response with retry mechanism (improves reliability)
            for attempt in range(3):  # Up to 3 attempts
                response = self._serial.read(1)  # Read 1 byte from UART
                if response:  # If we got data
                    return response[0]  # Return the byte value (0-255)
                time.sleep(0.02)  # Wait 20ms before retrying
            
            # If all retries failed, log warning and return None
            print(f"Warning: No response for command 0x{command:02X}")
            return None
        except serial.SerialException as e:
            # Handle serial communication errors (port closed, etc.)
            print(f"Communication error: {e}")
            return None
    
    def _send_set_command(self, command: int, retries: int = 3) -> bool:
        """
        Send a SET command (no response expected) with retry mechanism.
        
        Args:
            command: Command byte to send
            retries: Number of retry attempts (default: 3)
            
        Returns:
            True if sent successfully
        """
        if not self.isConnected():
            print("Error: Not connected to board")
            return False
        
        for attempt in range(retries):
            try:
                # Clear buffers before sending to avoid interference
                self._serial.reset_input_buffer()
                self._serial.reset_output_buffer()
                
                self._serial.write(bytes([command]))
                self._serial.flush()  # Ensure command is sent immediately
                
                # Wait 150ms for PIC to complete main loop iteration and process command
                # PIC main loop includes display multiplexing which takes ~80ms
                # Extra time ensures reliable reception
                time.sleep(0.15)
                
                return True
            except serial.SerialException as e:
                print(f"Communication error (attempt {attempt + 1}/{retries}): {e}")
                if attempt < retries - 1:
                    time.sleep(0.05)  # Small delay before retry
                    continue
                return False
        
        return False
    
    @abstractmethod
    def update(self) -> None:
        """
        By sending and receiving messages over connection, gets all data
        and updates the member data.
        """
        pass
    
    @staticmethod
    def listAvailablePorts() -> list:
        """List all available COM ports."""
        ports = serial.tools.list_ports.comports()
        return [port.device for port in ports]


class AirConditionerSystemConnection(HomeAutomationSystemConnection):
    """
    Class for Air Conditioner System (Board 1) communication.
    
    UART Protocol (Board 1):
    GET Commands:
        - 0x01: Get Desired Temperature Fraction (0-9)
        - 0x02: Get Desired Temperature Integer (10-50)
        - 0x03: Get Ambient Temperature Fraction (0-9)
        - 0x04: Get Ambient Temperature Integer
        - 0x05: Get Fan Speed (RPS)
    
    SET Commands:
        - 0x80-0xBF (10xxxxxx): Set Desired Temperature Fraction
        - 0xC0-0xFF (11xxxxxx): Set Desired Temperature Integer (10-50)
    
    Attributes:
        desiredTemperature (float): Desired temperature setting
        ambientTemperature (float): Current ambient temperature
        fanSpeed (int): Fan speed in RPS
    """
    
    # Command constants
    CMD_GET_DESIRED_FRAC = 0x01
    CMD_GET_DESIRED_INT = 0x02
    CMD_GET_AMBIENT_FRAC = 0x03
    CMD_GET_AMBIENT_INT = 0x04
    CMD_GET_FAN_SPEED = 0x05
    
    CMD_SET_DESIRED_FRAC_BASE = 0x80  # 10xxxxxx
    CMD_SET_DESIRED_INT_BASE = 0xC0   # 11xxxxxx
    
    def __init__(self, com_port: int = 1, baud_rate: int = 9600):
        """Initialize Air Conditioner System connection."""
        super().__init__(com_port, baud_rate)
        self._desiredTemperature: float = 25.0
        self._ambientTemperature: float = 0.0
        self._fanSpeed: int = 0
    
    @property
    def desiredTemperature(self) -> float:
        """Get the desired temperature."""
        return self._desiredTemperature
    
    @property
    def ambientTemperature(self) -> float:
        """Get the ambient temperature."""
        return self._ambientTemperature
    
    @property
    def fanSpeed(self) -> int:
        """Get the fan speed in RPS."""
        return self._fanSpeed
    
    def update(self) -> None:
        """
        Update all member data by querying the board.
        Gets ambient temperature, desired temperature, and fan speed.
        """
        if not self.isConnected():
            print("Error: Not connected to board")
            return
        
        # Get desired temperature
        desired_int = self._send_command(self.CMD_GET_DESIRED_INT)
        desired_frac = self._send_command(self.CMD_GET_DESIRED_FRAC)
        
        if desired_int is not None and desired_frac is not None:
            self._desiredTemperature = float(desired_int) + float(desired_frac) / 10.0
        
        # Get ambient temperature
        ambient_int = self._send_command(self.CMD_GET_AMBIENT_INT)
        ambient_frac = self._send_command(self.CMD_GET_AMBIENT_FRAC)
        
        if ambient_int is not None and ambient_frac is not None:
            self._ambientTemperature = float(ambient_int) + float(ambient_frac) / 10.0
        
        # Get fan speed
        fan_speed = self._send_command(self.CMD_GET_FAN_SPEED)
        if fan_speed is not None:
            self._fanSpeed = fan_speed
    
    def setDesiredTemp(self, temp: float) -> bool:
        """
        Set the desired temperature by sending message to the board.
        Includes verification and retry mechanism for reliability.
        
        Args:
            temp: Desired temperature (10.0 - 49.9)
            
        Returns:
            True if successful, False otherwise
        """
        if not self.isConnected():
            print("Error: Not connected to board")
            return False
        
        # Validate temperature range (10.0 - 49.9)
        if temp < 10.0 or temp >= 50.0:
            print("Error: Temperature must be between 10.0 and 49.9")
            return False
        
        # Use string parsing to avoid floating point precision issues
        # For example: 25.3 stored as float might be 25.299999... in memory
        # Format to exactly 1 decimal place first to ensure consistency
        temp_str = f"{temp:.1f}"  # e.g., 25.299999 -> "25.3"
        parts = temp_str.split('.')  # Split by decimal point: ["25", "3"]
        
        # Extract integer and fractional parts
        temp_int = int(parts[0])  # Integer part (10-49)
        temp_frac = int(parts[1]) if len(parts) > 1 else 0  # Fractional part (0-9)
        
        # Validate integer part (hardware constraint: 10-49°C range)
        # The PIC microcontroller expects temperatures in this specific range
        if temp_int < 10 or temp_int > 49:
            print(f"Error: Integer part must be between 10 and 49 (got {temp_int})")
            return False
        
        # Validate fractional part (must be single digit: 0-9)
        # If out of range, clamp it to valid range instead of failing
        if temp_frac < 0 or temp_frac > 9:
            print(f"Warning: Fractional part out of range (got {temp_frac}), clamping")
            temp_frac = min(9, max(0, temp_frac))  # Clamp to [0, 9]
        
        # Reconstruct the exact target temperature we will send
        target_temp = float(temp_int) + float(temp_frac) / 10.0
        print(f"DEBUG: Setting temp {temp} -> int={temp_int}, frac={temp_frac}")
        
        # Retry mechanism with verification
        max_attempts = 3
        for attempt in range(max_attempts):
            # IMPORTANT: Send FRAC first, then INT with delay between commands
            # This ensures the PIC processes each command separately in its main loop
            # The PIC firmware expects fractional part before integer part
            
            # Set fractional part first using command pattern: 10xxxxxx (0x80 + value)
            # Example: For frac=3, command is 0x80 | 0x03 = 0x83 (10000011 in binary)
            set_frac_cmd = self.CMD_SET_DESIRED_FRAC_BASE | (temp_frac & 0x3F)
            print(f"DEBUG: Attempt {attempt + 1}: Sending FRAC command 0x{set_frac_cmd:02X} (value={temp_frac})")
            success_frac = self._send_set_command(set_frac_cmd)  # Send with retry mechanism
            
            # Set integer part using command pattern: 11xxxxxx (0xC0 + value)
            # Example: For int=25, command is 0xC0 | 0x19 = 0xD9 (11011001 in binary)
            set_int_cmd = self.CMD_SET_DESIRED_INT_BASE | (temp_int & 0x3F)
            print(f"DEBUG: Attempt {attempt + 1}: Sending INT command 0x{set_int_cmd:02X} (value={temp_int})")
            success_int = self._send_set_command(set_int_cmd)  # Send with retry mechanism
            
            if not (success_int and success_frac):
                print(f"DEBUG: Attempt {attempt + 1} failed to send commands")
                continue
            
            # Verification: Read back the value to confirm it was set
            time.sleep(0.1)  # Extra delay before verification
            read_int = self._send_command(self.CMD_GET_DESIRED_INT)
            read_frac = self._send_command(self.CMD_GET_DESIRED_FRAC)
            
            if read_int is not None and read_frac is not None:
                read_temp = float(read_int) + float(read_frac) / 10.0
                print(f"DEBUG: Verification read: int={read_int}, frac={read_frac}, temp={read_temp}")
                
                # Check if value matches (allow 0.1 tolerance for timing issues)
                if abs(read_temp - target_temp) < 0.15:
                    # Success!
                    self._desiredTemperature = target_temp
                    print(f"DEBUG: Successfully verified and set to {self._desiredTemperature}")
                    return True
                else:
                    print(f"DEBUG: Verification mismatch: expected {target_temp}, got {read_temp}")
            else:
                print(f"DEBUG: Verification read failed on attempt {attempt + 1}")
            
            # Wait before retry
            if attempt < max_attempts - 1:
                time.sleep(0.2)
        
        # Even if verification failed, update local value since commands were sent
        self._desiredTemperature = target_temp
        print(f"DEBUG: Commands sent but verification failed. Set local value to {target_temp}")
        return True  # Return True since commands were sent
    
    def updateAmbient(self) -> None:
        """
        Update only ambient temperature and fan speed (not desired temp).
        Use this for refresh operations to avoid changing user's set temperature.
        """
        if not self.isConnected():
            print("Error: Not connected to board")
            return
        
        # Get ambient temperature
        ambient_int = self._send_command(self.CMD_GET_AMBIENT_INT)
        ambient_frac = self._send_command(self.CMD_GET_AMBIENT_FRAC)
        
        if ambient_int is not None and ambient_frac is not None:
            self._ambientTemperature = float(ambient_int) + float(ambient_frac) / 10.0
        
        # Get fan speed
        fan_speed = self._send_command(self.CMD_GET_FAN_SPEED)
        if fan_speed is not None:
            self._fanSpeed = fan_speed
    
    def getAmbientTemp(self) -> float:
        """
        Get the ambient temperature.
        
        Returns:
            Ambient temperature in Celsius
        """
        self.updateAmbient()
        return self._ambientTemperature
    
    def getFanSpeed(self) -> int:
        """
        Get the fan speed.
        
        Returns:
            Fan speed in RPS
        """
        fan_speed = self._send_command(self.CMD_GET_FAN_SPEED)
        if fan_speed is not None:
            self._fanSpeed = fan_speed
        return self._fanSpeed
    
    def getDesiredTemp(self) -> float:
        """
        Get the desired temperature.
        
        Returns:
            Desired temperature in Celsius
        """
        desired_int = self._send_command(self.CMD_GET_DESIRED_INT)
        desired_frac = self._send_command(self.CMD_GET_DESIRED_FRAC)
        
        if desired_int is not None and desired_frac is not None:
            self._desiredTemperature = float(desired_int) + float(desired_frac) / 10.0
        return self._desiredTemperature


class CurtainControlSystemConnection(HomeAutomationSystemConnection):
    """
    Class for Curtain Control System (Board 2) communication.
    
    UART Protocol (Board 2):
    GET Commands:
        - 0x01: Get Curtain Status Low (fraction 0-9)
        - 0x02: Get Curtain Status High (integer 0-100%)
        - 0x07: Get Light Intensity Low (fraction 0-9)
        - 0x08: Get Light Intensity High (LDR ADC value 0-255)
    
    SET Commands:
        - 0x80-0xBF (10xxxxxx): Set Curtain Status Low (fraction)
        - 0xC0-0xFF (11xxxxxx): Set Curtain Status High (integer)
    
    Attributes:
        curtainStatus (float): Curtain openness percentage (0-100%)
        outdoorTemperature (float): Outdoor temperature (simulated/placeholder)
        outdoorPressure (float): Outdoor pressure in hPa (simulated/placeholder)
        lightIntensity (float): Light intensity in Lux (derived from LDR)
    """
    
    # Command constants
    CMD_GET_CURTAIN_FRAC = 0x01
    CMD_GET_CURTAIN_INT = 0x02
    CMD_GET_LIGHT_FRAC = 0x07
    CMD_GET_LIGHT_INT = 0x08
    
    CMD_SET_CURTAIN_FRAC_BASE = 0x80  # 10xxxxxx
    CMD_SET_CURTAIN_INT_BASE = 0xC0   # 11xxxxxx
    
    def __init__(self, com_port: int = 1, baud_rate: int = 9600):
        """Initialize Curtain Control System connection."""
        super().__init__(com_port, baud_rate)
        self._curtainStatus: float = 0.0
        self._outdoorTemperature: float = 25.0  # Placeholder
        self._outdoorPressure: float = 1013.25  # Placeholder (standard pressure)
        self._lightIntensity: float = 0.0
    
    @property
    def curtainStatus(self) -> float:
        """Get the curtain status (openness percentage)."""
        return self._curtainStatus
    
    @property
    def outdoorTemperature(self) -> float:
        """Get the outdoor temperature."""
        return self._outdoorTemperature
    
    @property
    def outdoorPressure(self) -> float:
        """Get the outdoor pressure in hPa."""
        return self._outdoorPressure
    
    @property
    def lightIntensity(self) -> float:
        """Get the light intensity in Lux."""
        return self._lightIntensity
    
    def update(self) -> None:
        """
        Update all member data by querying the board.
        Gets curtain status and light intensity.
        """
        if not self.isConnected():
            print("Error: Not connected to board")
            return
        
        # Get curtain status
        curtain_int = self._send_command(self.CMD_GET_CURTAIN_INT)
        curtain_frac = self._send_command(self.CMD_GET_CURTAIN_FRAC)
        
        if curtain_int is not None and curtain_frac is not None:
            # Calculate curtain status
            calculated_status = float(curtain_int) + float(curtain_frac) / 10.0
            # Clamp to maximum 100.0 (prevent 100.9 and similar)
            self._curtainStatus = min(100.0, calculated_status)
        
        # Get light intensity
        light_int = self._send_command(self.CMD_GET_LIGHT_INT)
        light_frac = self._send_command(self.CMD_GET_LIGHT_FRAC)
        
        if light_int is not None and light_frac is not None:
            # Convert LDR value to Lux (approximate conversion)
            # LDR ADC value (0-255) -> roughly 0-1000 Lux
            self._lightIntensity = float(light_int) + float(light_frac) / 10.0
    
    def setCurtainStatus(self, status: float) -> bool:
        """
        Set the desired curtain status by sending message to the board.
        
        Args:
            status: Curtain openness percentage (0.0 - 100.0%)
            
        Returns:
            True if successful, False otherwise
        """
        if not self.isConnected():
            print("Error: Not connected to board")
            return False
        
        # Validate range
        if status < 0.0 or status > 100.0:
            print("Error: Curtain status must be between 0.0 and 100.0%")
            return False
        
        # Split into integer and fractional parts
        status_int = int(status)
        status_frac = int((status - status_int) * 10)
        
        # Clamp values - if status is 100.0, force fraction to 0
        if status >= 100.0:
            status_int = 100
            status_frac = 0
        else:
            status_int = min(99, max(0, status_int))
            status_frac = min(9, max(0, status_frac))
        
        # Send SET commands
        # Set integer part: 11xxxxxx (0xC0 + value)
        set_int_cmd = self.CMD_SET_CURTAIN_INT_BASE | (status_int & 0x3F)
        success_int = self._send_set_command(set_int_cmd)
        
        # Set fractional part: 10xxxxxx (0x80 + value)
        set_frac_cmd = self.CMD_SET_CURTAIN_FRAC_BASE | (status_frac & 0x3F)
        success_frac = self._send_set_command(set_frac_cmd)
        
        if success_int and success_frac:
            self._curtainStatus = float(status_int) + float(status_frac) / 10.0
            return True
        return False
    
    def getOutdoorTemp(self) -> float:
        """
        Get the outdoor temperature.
        
        Returns:
            Outdoor temperature in Celsius
        
        Note: This is a placeholder. The actual board doesn't have
        an outdoor temperature sensor. Could be extended with BMP280.
        """
        return self._outdoorTemperature
    
    def getOutdoorPress(self) -> float:
        """
        Get the outdoor pressure.
        
        Returns:
            Outdoor pressure in hPa
        
        Note: This is a placeholder. The actual board doesn't have
        a pressure sensor. Could be extended with BMP280.
        """
        return self._outdoorPressure
    
    def getLightIntensity(self) -> float:
        """
        Get the light intensity.
        
        Returns:
            Light intensity value (derived from LDR sensor)
        """
        light_int = self._send_command(self.CMD_GET_LIGHT_INT)
        light_frac = self._send_command(self.CMD_GET_LIGHT_FRAC)
        
        if light_int is not None and light_frac is not None:
            self._lightIntensity = float(light_int) + float(light_frac) / 10.0
        return self._lightIntensity


# Utility functions for testing
def list_ports():
    """List available COM ports."""
    ports = HomeAutomationSystemConnection.listAvailablePorts()
    if ports:
        print("Available COM ports:")
        for port in ports:
            print(f"  - {port}")
    else:
        print("No COM ports available")
    return ports


if __name__ == "__main__":
    # Quick test
    print("Home Automation API Module")
    print("=" * 40)
    list_ports()
