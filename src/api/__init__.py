"""
API Module for Home Automation System
Handles serial communication with PIC16F877A boards
"""

from .home_automation_api import (
    HomeAutomationSystemConnection,
    AirConditionerSystemConnection,
    CurtainControlSystemConnection
)

__all__ = [
    'HomeAutomationSystemConnection',
    'AirConditionerSystemConnection',
    'CurtainControlSystemConnection'
]
