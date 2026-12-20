;==============================================================================
; Home Automation - Air Conditioner System
; PIC16F877A Microcontroller
; Crystal: 4 MHz
;==============================================================================
; WORKING VERSION - Keypad using polling mode (same as keypad_test.asm)
; Pin Configuration:
;   RA0: LM35 Temperature Sensor (Analog)
;   RA1-RA3: Keypad Columns 1-3
;   RA4: 7-Segment D4 (Mode indicator)
;   RB0: Keypad Column 4
;   RB4-RB7: Keypad Rows 1-4
;   RC0: Heater
;   RC1: Fan/Cooler
;   RC2: Tachometer input
;   RC3: Input Mode LED (Blue)
;   RC4: Success LED (Green)
;   RC5: Error LED (Red)
;   RC6: UART TX
;   RC7: UART RX
;   RD0-RD7: 7-Segment Display
;==================================Tunay Aktug, Alper Ozdemir

    PROCESSOR 16F877A
    #include <xc.inc>
    
; Configuration Bits
    CONFIG CP = OFF
    CONFIG CPD = OFF
    CONFIG WDTE = OFF
    CONFIG BOREN = OFF
    CONFIG PWRTE = ON
    CONFIG FOSC = HS
    CONFIG LVP = OFF
    CONFIG WRT = OFF

;==============================================================================
; Variable Definitions
;==============================================================================
    PSECT udata_bank0

; Temperature Variables
DESIRED_TEMP_INT:   DS 1
DESIRED_TEMP_FRAC:  DS 1
AMBIENT_TEMP_INT:   DS 1
AMBIENT_TEMP_FRAC:  DS 1

; Fan Speed
FAN_SPEED:          DS 1

; Control State Variables
HEATER_STATE:       DS 1    ; 0=OFF, 1=ON (for dead zone tracking)

; Keypad Variables
KEY_VALUE:          DS 1
INPUT_MODE:         DS 1
DIGIT_COUNT:        DS 1
TEMP_DIGIT1:        DS 1
TEMP_DIGIT2:        DS 1
TEMP_FRAC:          DS 1
HAS_DECIMAL:        DS 1

; ADC Variables
ADC_RESULT_H:       DS 1
ADC_RESULT_L:       DS 1

; Display Variables [R2.1.3-1]
DISPLAY_MODE:       DS 1    ; 0=Desired, 1=Ambient, 2=Fan Speed
DISPLAY_TIMER:      DS 1    ; Counter for 2-second intervals
CURRENT_DIGIT:      DS 1    ; Current digit being displayed (0-3 for MUX)
MUX_DIGIT0:         DS 1    ; Digit 0 value (tens)
MUX_DIGIT1:         DS 1    ; Digit 1 value (ones)
MUX_DIGIT2:         DS 1    ; Digit 2 value (decimal point indicator)
MUX_DIGIT3:         DS 1    ; Digit 3 value (fraction)

; Temporary Registers
TEMP_W:             DS 1
TEMP_REG:           DS 1
ROW_VAL:            DS 1
CALC_TEMP:          DS 1
DELAY_CNT1:         DS 1
DELAY_CNT2:         DS 1
DELAY_CNT3:         DS 1

;==============================================================================
; Key Codes
;==============================================================================
#define KEY_1       0x00
#define KEY_2       0x01
#define KEY_3       0x02
#define KEY_A       0x03
#define KEY_4       0x04
#define KEY_5       0x05
#define KEY_6       0x06
#define KEY_B       0x07
#define KEY_7       0x08
#define KEY_8       0x09
#define KEY_9       0x0A
#define KEY_C       0x0B
#define KEY_STAR    0x0C
#define KEY_0       0x0D
#define KEY_HASH    0x0E
#define KEY_D       0x0F
#define KEY_NONE    0xFF

;==============================================================================
; Reset Vector
;==============================================================================
    PSECT resetVec,class=CODE,delta=2
    ORG     0x0000
    GOTO    MAIN

;==============================================================================
; Interrupt Vector (not used - polling mode)
;==============================================================================
    PSECT intVec,class=CODE,delta=2
    ORG     0x0004
    RETFIE

;==============================================================================
; Main Program
;==============================================================================
    PSECT code
MAIN:
    CALL    INIT_PORTS
    CALL    INIT_ADC
    CALL    INIT_UART
    CALL    INIT_VARIABLES
    
    ; Set default desired temperature to 27.5�C
    MOVLW   27
    banksel DESIRED_TEMP_INT
    MOVWF   DESIRED_TEMP_INT
    MOVLW   5
    MOVWF   DESIRED_TEMP_FRAC

;==============================================================================
; Main Loop
;==============================================================================
MAIN_LOOP:
    ; Read current temperature from LM35 sensor
    CALL    READ_TEMPERATURE
    
    ; Update fan speed based on fan state (simulated RPM)
    CALL    UPDATE_FAN_SPEED
    
    ; Control heater/fan based on temperature difference
    CALL    CONTROL_TEMPERATURE
    
    ; Process keypad input for temperature setting
    CALL    PROCESS_KEYPAD
    
    ; Update display multiple times for stable multiplexing
    ; Each call shows one digit, need 4 calls per full refresh
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    
    ; Additional display refreshes for stable multiplexing
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    CALL    UPDATE_DISPLAY
    CALL    DELAY_5MS
    
    ; Check for incoming UART commands from external controller
    CALL    CHECK_UART_COMMAND
    
    GOTO    MAIN_LOOP

;==============================================================================
; INIT_PORTS
;==============================================================================
INIT_PORTS:
    ; ADCON1: Configure ADC module - RA0 analog input, rest digital, right-justified result
    banksel ADCON1
    MOVLW   0x8E                ; Right justified, RA0 analog, RE as digital
    MOVWF   ADCON1
    
    ; TRISA: RA0=input (ADC), RA1-RA3=output (keypad cols), RA4=output (D4)
    banksel TRISA
    MOVLW   0x01                ; Only RA0 as input
    MOVWF   TRISA
    
    ; TRISB: RB0=output (col4), RB4-RB7=input (rows)
    MOVLW   0xF0
    MOVWF   TRISB
    
    ; Enable PORTB weak pull-ups for keypad row inputs
    banksel OPTION_REG
    BCF     OPTION_REG, 7       ; Clear NOT_RBPU bit to enable pull-ups
    
    ; TRISC: Configure PORTC - RC2=tachometer input, RC6/RC7=UART pins
    banksel TRISC
    MOVLW   0xC4                ; RC2, RC6, RC7 as inputs (bits 2,6,7)
    MOVWF   TRISC
    
    ; TRISD: Configure PORTD - all pins as outputs for 7-segment data bus
    CLRF    TRISD
    
    ; TRISE: Configure PORTE - RE0-RE2 as outputs for digit multiplexing
    CLRF    TRISE
    
    ; Initialize all port output states
    banksel PORTA
    MOVLW   0x0E                ; RA1-RA3 HIGH (keypad cols idle), RA4 LOW (D4 off)
    MOVWF   PORTA
    
    banksel PORTB
    BSF     PORTB, 0            ; RB0 HIGH (keypad col4 idle)
    
    banksel PORTC
    CLRF    PORTC               ; All LEDs OFF, heater/fan OFF
    
    banksel PORTE
    CLRF    PORTE               ; All 7-segment digit selects OFF
    
    banksel PORTD
    MOVLW   0x40                ; Show "-" on 7-segment display
    MOVWF   PORTD
    
    RETURN

;==============================================================================
; INIT_ADC - Initialize ADC module for temperature sensor
;==============================================================================
INIT_ADC:
    banksel ADCON0
    MOVLW   0x81                ; Fosc/32 clock, Channel 0 (RA0), ADC enabled
    MOVWF   ADCON0
    RETURN

;==============================================================================
; INIT_VARIABLES - Initialize all system variables to default states
;==============================================================================
INIT_VARIABLES:
    banksel INPUT_MODE
    CLRF    INPUT_MODE          ; Clear input mode flag
    CLRF    DIGIT_COUNT         ; Reset digit counter
    CLRF    TEMP_DIGIT1         ; Clear first digit buffer
    CLRF    TEMP_DIGIT2         ; Clear second digit buffer
    CLRF    TEMP_FRAC           ; Clear fraction buffer
    CLRF    HAS_DECIMAL         ; Clear decimal point flag
    CLRF    FAN_SPEED           ; Initialize fan speed to 0
    CLRF    DISPLAY_MODE        ; Start with Desired temp display
    CLRF    DISPLAY_TIMER       ; Reset display mode timer
    CLRF    CURRENT_DIGIT       ; Start with digit 0 for multiplexing
    CLRF    MUX_DIGIT0          ; Clear tens digit
    CLRF    MUX_DIGIT1          ; Clear ones digit
    CLRF    MUX_DIGIT2          ; Clear decimal indicator
    CLRF    MUX_DIGIT3          ; Clear fraction digit
    MOVLW   KEY_NONE
    MOVWF   KEY_VALUE           ; Initialize keypad to no key pressed
    
    ; Initialize heater state to OFF
    banksel HEATER_STATE
    CLRF    HEATER_STATE
    
    ; Set default ambient temperature to 27.5�C
    MOVLW   27
    banksel AMBIENT_TEMP_INT
    MOVWF   AMBIENT_TEMP_INT
    MOVLW   5
    MOVWF   AMBIENT_TEMP_FRAC
    
    RETURN

;==============================================================================
; INIT_UART - Initialize UART for 9600 baud @ 4MHz
;==============================================================================
INIT_UART:
    ; SPBRG for 9600 baud @ 4MHz with BRGH=1 (High Speed Mode)
    ; Baud = Fosc / (16 * (SPBRG + 1))
    ; 9600 = 4000000 / (16 * (SPBRG + 1))
    ; SPBRG = 25 ? 9615 baud (0.16% error)
    banksel SPBRG
    MOVLW   25
    MOVWF   SPBRG
    
    ; TXSTA: BRGH=1 (High Speed), TXEN=1 (Enable TX), SYNC=0 (Async)
    banksel TXSTA
    MOVLW   0x24                ; 0b00100100: BRGH=1, TXEN=1
    MOVWF   TXSTA
    
    ; RCSTA: SPEN=1 (Serial Port Enable)
    banksel RCSTA
    MOVLW   0x90                ; 0b10010000: SPEN=1, CREN=1
    MOVWF   RCSTA
    
    RETURN

;==============================================================================
; READ_TEMPERATURE - Read LM35 temperature sensor via ADC
;==============================================================================
READ_TEMPERATURE:
    banksel ADCON0
    BSF     ADCON0, 2           ; Start ADC conversion (set GO/DONE bit)
    
WAIT_ADC:
    BTFSC   ADCON0, 2           ; Wait for conversion to complete
    GOTO    WAIT_ADC            ; Loop while GO/DONE bit is set
    
    MOVF    ADRESH, W
    banksel ADC_RESULT_H
    MOVWF   ADC_RESULT_H
    
    banksel ADRESL
    MOVF    ADRESL, W
    banksel ADC_RESULT_L
    MOVWF   ADC_RESULT_L
    
    ; Calibration: Subtract 1 from ADC result to fix 0.5�C offset
    banksel ADC_RESULT_L
    MOVLW   1
    SUBWF   ADC_RESULT_L, F
    BTFSS   STATUS, 0           ; Check carry (C=0 means borrow occurred)
    DECF    ADC_RESULT_H, F     ; If borrow, decrement high byte
    
    ; Convert ADC to temperature: Temp = ADC / 2 (integer part)
    banksel ADC_RESULT_L
    MOVF    ADC_RESULT_L, W
    banksel TEMP_REG
    MOVWF   TEMP_REG
    BCF     STATUS, 0           ; Clear carry before shift
    RRF     TEMP_REG, F         ; Divide by 2 (right shift)
    
    ; Handle bit 0 of high byte (carry from high to low)
    banksel ADC_RESULT_H
    BTFSC   ADC_RESULT_H, 0
    BSF     TEMP_REG, 7         ; Set MSB if ADC_H bit 0 was set
    
    ; Save integer temperature value
    banksel TEMP_REG
    MOVF    TEMP_REG, W
    banksel AMBIENT_TEMP_INT
    MOVWF   AMBIENT_TEMP_INT
    
    ; ===== FRACTIONAL PART: ADC mod 10 -> 0-9 (0.0 to 0.9�C) =====
    ; This gives 0.1�C resolution display
    banksel ADC_RESULT_L
    MOVF    ADC_RESULT_L, W
    banksel TEMP_REG
    MOVWF   TEMP_REG            ; TEMP_REG = ADC_L
    
CALC_MOD10:
    ; Calculate ADC_L mod 10 using repeated subtraction
    MOVLW   10
    SUBWF   TEMP_REG, W         ; W = TEMP_REG - 10
    BTFSS   STATUS, 0           ; C=0 if TEMP_REG < 10
    GOTO    CALC_FRAC_DONE      ; Done, TEMP_REG has remainder (0-9)
    MOVWF   TEMP_REG            ; TEMP_REG = TEMP_REG - 10
    GOTO    CALC_MOD10
    
CALC_FRAC_DONE:
    ; TEMP_REG = ADC_L mod 10 (0-9) - this is our fractional value
    banksel TEMP_REG
    MOVF    TEMP_REG, W
    banksel AMBIENT_TEMP_FRAC
    MOVWF   AMBIENT_TEMP_FRAC
    RETURN

;==============================================================================
; UPDATE_FAN_SPEED - Simulated fan speed based on fan state
; If fan (RC1) is ON, show speed; if OFF, show 0
;==============================================================================
UPDATE_FAN_SPEED:
    banksel PORTC
    BTFSS   PORTC, 1            ; Is fan ON (RC1)?
    GOTO    FAN_SPEED_ZERO
    
    ; Fan is ON - set simulated speed (12 RPS)
    MOVLW   12
    banksel FAN_SPEED
    MOVWF   FAN_SPEED
    RETURN

FAN_SPEED_ZERO:
    banksel FAN_SPEED
    CLRF    FAN_SPEED
    RETURN

;==============================================================================
; CONTROL_TEMPERATURE - Dead zone (hysteresis) control
; 
; Dead zone logic (UPDATED):
; - Heater turns ON when: ambient < (desired - 2)
; - Heater turns OFF when: ambient >= desired
; - Fan turns ON when: ambient > (desired + 1.0)
; - Fan turns OFF when: ambient <= desired
; - Dead zones: (desired-2 to desired) for heating, (desired to desired+1.0) for cooling
;==============================================================================
CONTROL_TEMPERATURE:
    ; Strategy: Calculate difference = Desired - Ambient
    ; If diff > 2: Heat needed (turn heater ON)
    ; If diff >= 0 and <= 2: Dead zone (both OFF) - unless heater already ON
    ; If diff < 0 and >= -0.5: Small overshoot, both OFF (cooling dead zone)
    ; If diff < -0.5: Cool needed (turn fan ON)
    
    ; Step 1: Compare integer parts to get rough difference
    banksel DESIRED_TEMP_INT
    MOVF    DESIRED_TEMP_INT, W     ; W = Desired_int
    banksel AMBIENT_TEMP_INT
    SUBWF   AMBIENT_TEMP_INT, W     ; W = Ambient_int - Desired_int
    banksel TEMP_REG
    MOVWF   TEMP_REG                ; Save rough difference
    
    ; Check if integers show we need cooling (Ambient > Desired)
    BTFSS   STATUS, 0               ; C=0 means Ambient_int < Desired_int
    GOTO    CHECK_HEATING_NEEDED    ; Might need heating, check further
    
    ; C=1: Ambient_int >= Desired_int
    BTFSC   STATUS, 2               ; Z=1 means equal integers
    GOTO    CHECK_EQUAL_FRAC        ; Check fractions to decide
    
    ; Ambient_int > Desired_int (by at least 1 degree)
    ; Check if difference is exactly 1 - might still be in dead zone
    banksel TEMP_REG
    MOVF    TEMP_REG, W
    SUBLW   1                       ; W = 1 - difference
    BTFSC   STATUS, 2               ; Z=1 if difference = 1
    GOTO    CHECK_COOLING_FRAC      ; Difference is exactly 1, check fractions
    ; Difference > 1 degree, definitely need cooling
    GOTO    CTRL_COOL
    
CHECK_COOLING_FRAC:
    ; Integer difference is 1, check if total >= 1.0 threshold
    ; If Ambient_frac >= Desired_frac, difference >= 1.0, need cooling
    banksel DESIRED_TEMP_FRAC
    MOVF    DESIRED_TEMP_FRAC, W
    banksel AMBIENT_TEMP_FRAC
    SUBWF   AMBIENT_TEMP_FRAC, W    ; W = Ambient_frac - Desired_frac
    BTFSC   STATUS, 0               ; C=1 if Ambient_frac >= Desired_frac
    GOTO    CTRL_COOL               ; Total diff >= 1.0, need cooling
    ; Total diff < 1.0, stay in dead zone
    GOTO    CTRL_OFF

CHECK_EQUAL_FRAC:
    ; Integer parts are equal, check fractions for 0.5 degree cooling threshold
    banksel DESIRED_TEMP_FRAC
    MOVF    DESIRED_TEMP_FRAC, W
    banksel AMBIENT_TEMP_FRAC
    SUBWF   AMBIENT_TEMP_FRAC, W    ; W = Ambient_frac - Desired_frac
    
    BTFSC   STATUS, 2               ; Z=1? (exactly equal)
    GOTO    CTRL_OFF                ; Exactly equal -> both OFF
    
    BTFSS   STATUS, 0               ; C=1? (Ambient_frac >= Desired_frac)
    GOTO    CHECK_HEATING_NEEDED    ; Ambient < Desired by fraction
    
    ; Ambient > Desired by fraction only (integers are equal)
    ; Check if difference >= 10 (1.0 degrees) for cooling threshold
    ; W already contains Ambient_frac - Desired_frac (positive value)
    banksel TEMP_REG
    MOVWF   TEMP_REG                ; Save fractional difference
    
    MOVLW   10                      ; 1.0 degree threshold
    SUBWF   TEMP_REG, W             ; W = frac_diff - 10
    BTFSC   STATUS, 0               ; C=1 if frac_diff >= 10
    GOTO    CTRL_COOL               ; Difference >= 0.5 degree, need cooling
    
    ; Difference < 0.5 degree, stay in cooling dead zone
    GOTO    CTRL_OFF

CHECK_HEATING_NEEDED:
    ; We know Ambient <= Desired
    ; Calculate exact difference: Desired - Ambient (in integer degrees)
    
    banksel AMBIENT_TEMP_INT
    MOVF    AMBIENT_TEMP_INT, W     ; W = Ambient_int
    banksel DESIRED_TEMP_INT
    SUBWF   DESIRED_TEMP_INT, W     ; W = Desired_int - Ambient_int
    banksel TEMP_REG
    MOVWF   TEMP_REG                ; Save difference
    
    ; If difference is 0 or 1 degree -> Dead zone (unless heater is running)
    ; If difference >= 2 degrees -> Turn heater ON
    
    MOVF    TEMP_REG, W
    BTFSC   STATUS, 2               ; Z=1? (difference = 0)
    GOTO    APPLY_DEADZONE_LOGIC    ; 0 degree difference
    
    SUBLW   1                       ; W = 1 - difference
    BTFSC   STATUS, 0               ; C=1 if difference <= 1
    GOTO    APPLY_DEADZONE_LOGIC    ; 1 degree difference -> dead zone
    
    ; Difference >= 2 degrees, turn heater ON
    GOTO    CTRL_HEAT

APPLY_DEADZONE_LOGIC:
    ; We're in the dead zone (0-1 degree difference)
    ; If heater is already ON, keep it ON until we reach desired temp
    ; If heater is OFF, keep it OFF (stay in dead zone)
    
    banksel HEATER_STATE
    BTFSC   HEATER_STATE, 0         ; Is heater currently ON?
    GOTO    CTRL_HEAT               ; Yes, keep heating until desired reached
    
    ; Heater is OFF, stay in dead zone
    GOTO    CTRL_OFF

CTRL_HEAT:
    banksel PORTC
    BSF     PORTC, 0                ; Heater ON
    BCF     PORTC, 1                ; Fan OFF
    
    ; Update heater state
    banksel HEATER_STATE
    MOVLW   1
    MOVWF   HEATER_STATE
    RETURN

CTRL_COOL:
    banksel PORTC
    BCF     PORTC, 0                ; Heater OFF
    BSF     PORTC, 1                ; Fan ON
    
    ; Update heater state
    banksel HEATER_STATE
    CLRF    HEATER_STATE
    RETURN

CTRL_OFF:
    banksel PORTC
    BCF     PORTC, 0                ; Heater OFF
    BCF     PORTC, 1                ; Fan OFF
    
    ; Update heater state
    banksel HEATER_STATE
    CLRF    HEATER_STATE
    RETURN

;==============================================================================
; PROCESS_KEYPAD - Polling mode
;==============================================================================
PROCESS_KEYPAD:
    CALL    SCAN_KEYPAD
    
    ; Check if any key is currently pressed
    banksel KEY_VALUE
    MOVLW   KEY_NONE
    SUBWF   KEY_VALUE, W
    BTFSC   STATUS, 2
    RETURN                          ; No key pressed, return
    
    ; Check if system is in input mode
    banksel INPUT_MODE
    BTFSC   INPUT_MODE, 0
    GOTO    HANDLE_INPUT_KEY        ; Already in input mode, process digit
    
    ; Not in input mode - check for 'A'
    banksel KEY_VALUE
    MOVF    KEY_VALUE, W
    SUBLW   KEY_A
    BTFSS   STATUS, 2
    GOTO    KEY_DONE                ; Not 'A', ignore
    
    ; 'A' pressed - enter input mode
    CALL    ENTER_INPUT_MODE
    GOTO    KEY_DONE

HANDLE_INPUT_KEY:
    CALL    PROCESS_INPUT_KEY

KEY_DONE:
    CALL    DEBOUNCE_DELAY
    CALL    WAIT_KEY_RELEASE
    RETURN

;==============================================================================
; ENTER_INPUT_MODE - Enter temperature input mode when 'A' key pressed
;==============================================================================
ENTER_INPUT_MODE:
    banksel INPUT_MODE
    BSF     INPUT_MODE, 0       ; Set input mode flag
    CLRF    DIGIT_COUNT         ; Reset digit counter
    CLRF    TEMP_DIGIT1         ; Clear first digit
    CLRF    TEMP_DIGIT2         ; Clear second digit
    CLRF    TEMP_FRAC           ; Clear fraction digit
    CLRF    HAS_DECIMAL         ; Clear decimal flag
    
    ; Turn on blue LED to indicate input mode
    banksel PORTC
    BSF     PORTC, 3            ; Blue LED ON (RC3)
    
    ; Display 'A' on 7-segment to confirm
    banksel PORTD
    MOVLW   0x77                ; Segment code for 'A'
    MOVWF   PORTD
    
    RETURN

;==============================================================================
; SCAN_KEYPAD - Same as working keypad_test.asm
;==============================================================================
SCAN_KEYPAD:
    banksel KEY_VALUE
    MOVLW   KEY_NONE
    MOVWF   KEY_VALUE           ; Initialize to no key
    
    ; Scan Column 1 (RA1 LOW, others HIGH)
    banksel PORTA
    BCF     PORTA, 1            ; Set RA1 LOW
    BSF     PORTA, 2            ; Set RA2 HIGH
    BSF     PORTA, 3            ; Set RA3 HIGH
    banksel PORTB
    BSF     PORTB, 0            ; Set RB0 HIGH
    NOP                         ; Delay for signal stabilization
    NOP
    NOP
    
    ; Read row inputs (RB4-RB7)
    MOVF    PORTB, W
    ANDLW   0xF0                ; Mask upper nibble (rows)
    banksel ROW_VAL
    MOVWF   ROW_VAL
    
    ; Check which row is pressed (active low)
    BTFSS   ROW_VAL, 4          ; Check Row 1 (RB4)
    GOTO    SK_1                ; Key '1' pressed
    BTFSS   ROW_VAL, 5          ; Check Row 2 (RB5)
    GOTO    SK_4                ; Key '4' pressed
    BTFSS   ROW_VAL, 6          ; Check Row 3 (RB6)
    GOTO    SK_7                ; Key '7' pressed
    BTFSS   ROW_VAL, 7          ; Check Row 4 (RB7)
    GOTO    SK_STAR             ; Key '*' pressed
    
    ; Column 2 (RA2 LOW)
    banksel PORTA
    BSF     PORTA, 1
    BCF     PORTA, 2
    BSF     PORTA, 3
    NOP
    NOP
    NOP
    
    banksel PORTB
    MOVF    PORTB, W
    ANDLW   0xF0
    banksel ROW_VAL
    MOVWF   ROW_VAL
    
    BTFSS   ROW_VAL, 4
    GOTO    SK_2
    BTFSS   ROW_VAL, 5
    GOTO    SK_5
    BTFSS   ROW_VAL, 6
    GOTO    SK_8
    BTFSS   ROW_VAL, 7
    GOTO    SK_0
    
    ; Column 3 (RA3 LOW)
    banksel PORTA
    BSF     PORTA, 1
    BSF     PORTA, 2
    BCF     PORTA, 3
    NOP
    NOP
    NOP
    
    banksel PORTB
    MOVF    PORTB, W
    ANDLW   0xF0
    banksel ROW_VAL
    MOVWF   ROW_VAL
    
    BTFSS   ROW_VAL, 4
    GOTO    SK_3
    BTFSS   ROW_VAL, 5
    GOTO    SK_6
    BTFSS   ROW_VAL, 6
    GOTO    SK_9
    BTFSS   ROW_VAL, 7
    GOTO    SK_HASH
    
    ; Column 4 (RB0 LOW)
    banksel PORTA
    BSF     PORTA, 1
    BSF     PORTA, 2
    BSF     PORTA, 3
    banksel PORTB
    BCF     PORTB, 0
    NOP
    NOP
    NOP
    
    MOVF    PORTB, W
    ANDLW   0xF0
    banksel ROW_VAL
    MOVWF   ROW_VAL
    
    BTFSS   ROW_VAL, 4
    GOTO    SK_A
    BTFSS   ROW_VAL, 5
    GOTO    SK_B
    BTFSS   ROW_VAL, 6
    GOTO    SK_C
    BTFSS   ROW_VAL, 7
    GOTO    SK_D
    
    ; No key - restore
    banksel PORTA
    BSF     PORTA, 1
    BSF     PORTA, 2
    BSF     PORTA, 3
    banksel PORTB
    BSF     PORTB, 0
    RETURN

SK_0:
    MOVLW   KEY_0
    GOTO    SK_SAVE
SK_1:
    MOVLW   KEY_1
    GOTO    SK_SAVE
SK_2:
    MOVLW   KEY_2
    GOTO    SK_SAVE
SK_3:
    MOVLW   KEY_3
    GOTO    SK_SAVE
SK_4:
    MOVLW   KEY_4
    GOTO    SK_SAVE
SK_5:
    MOVLW   KEY_5
    GOTO    SK_SAVE
SK_6:
    MOVLW   KEY_6
    GOTO    SK_SAVE
SK_7:
    MOVLW   KEY_7
    GOTO    SK_SAVE
SK_8:
    MOVLW   KEY_8
    GOTO    SK_SAVE
SK_9:
    MOVLW   KEY_9
    GOTO    SK_SAVE
SK_A:
    MOVLW   KEY_A
    GOTO    SK_SAVE
SK_B:
    MOVLW   KEY_B
    GOTO    SK_SAVE
SK_C:
    MOVLW   KEY_C
    GOTO    SK_SAVE
SK_D:
    MOVLW   KEY_D
    GOTO    SK_SAVE
SK_STAR:
    MOVLW   KEY_STAR
    GOTO    SK_SAVE
SK_HASH:
    MOVLW   KEY_HASH
    GOTO    SK_SAVE

SK_SAVE:
    banksel KEY_VALUE
    MOVWF   KEY_VALUE
    banksel PORTA
    BSF     PORTA, 1
    BSF     PORTA, 2
    BSF     PORTA, 3
    banksel PORTB
    BSF     PORTB, 0
    RETURN

;==============================================================================
; PROCESS_INPUT_KEY - Process digit or special key during input mode
;==============================================================================
PROCESS_INPUT_KEY:
    banksel KEY_VALUE
    MOVF    KEY_VALUE, W
    banksel TEMP_W
    MOVWF   TEMP_W              ; Save key value
    
    ; Check if '#' key pressed (confirm input)
    MOVLW   KEY_HASH
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2
    GOTO    CONFIRM_INPUT       ; Confirm and save temperature
    
    ; Check if '*' key pressed (decimal point)
    MOVLW   KEY_STAR
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2
    GOTO    SET_DECIMAL         ; Set decimal point flag
    
    ; Convert to digit
    CALL    KEY_TO_DIGIT
    
    ; Check valid
    banksel TEMP_W
    MOVF    TEMP_W, W
    SUBLW   9
    BTFSS   STATUS, 0
    RETURN
    
    ; Display digit
    banksel TEMP_W
    MOVF    TEMP_W, W
    CALL    DISPLAY_DIGIT
    
    ; Store digit
    CALL    STORE_DIGIT
    
    RETURN

;==============================================================================
; SET_DECIMAL - Set decimal point after integer digits entered
;==============================================================================
SET_DECIMAL:
    banksel DIGIT_COUNT
    MOVF    DIGIT_COUNT, W
    BTFSC   STATUS, 2           ; Check if any digit entered
    RETURN                      ; No digits yet, ignore decimal
    
    banksel HAS_DECIMAL
    BTFSC   HAS_DECIMAL, 0      ; Check if decimal already set
    RETURN                      ; Already set, ignore
    
    BSF     HAS_DECIMAL, 0      ; Set decimal flag
    banksel PORTD
    BSF     PORTD, 7            ; Turn on decimal point on display
    RETURN

;==============================================================================
; STORE_DIGIT - Store entered digit in appropriate position
;==============================================================================
STORE_DIGIT:
    banksel HAS_DECIMAL
    BTFSC   HAS_DECIMAL, 0      ; Check if decimal point entered
    GOTO    STORE_FRAC          ; Store as fractional digit
    
    banksel DIGIT_COUNT
    MOVF    DIGIT_COUNT, W
    BTFSC   STATUS, 2           ; Check if first digit
    GOTO    STORE_D1            ; Store first digit
    
    SUBLW   1
    BTFSC   STATUS, 2           ; Check if second digit
    GOTO    STORE_D2            ; Store second digit
    
    RETURN                      ; More than 2 digits, ignore

STORE_D1:
    ; Store first digit
    banksel TEMP_W
    MOVF    TEMP_W, W
    banksel TEMP_DIGIT1
    MOVWF   TEMP_DIGIT1
    INCF    DIGIT_COUNT, F      ; Increment digit counter
    RETURN

STORE_D2:
    ; Store second digit
    banksel TEMP_W
    MOVF    TEMP_W, W
    banksel TEMP_DIGIT2
    MOVWF   TEMP_DIGIT2
    INCF    DIGIT_COUNT, F      ; Increment digit counter
    RETURN

STORE_FRAC:
    ; Store fractional digit
    banksel TEMP_W
    MOVF    TEMP_W, W
    banksel TEMP_FRAC
    MOVWF   TEMP_FRAC
    RETURN

;==============================================================================
; KEY_TO_DIGIT - Convert keypad key code to numeric digit (0-9)
;==============================================================================
KEY_TO_DIGIT:
    banksel TEMP_W
    
    ; Check for each digit key and convert
    MOVF    TEMP_W, W
    SUBLW   KEY_0
    BTFSC   STATUS, 2
    GOTO    KD_0
    
    MOVF    TEMP_W, W
    SUBLW   KEY_1
    BTFSC   STATUS, 2
    GOTO    KD_1
    
    MOVF    TEMP_W, W
    SUBLW   KEY_2
    BTFSC   STATUS, 2
    GOTO    KD_2
    
    MOVF    TEMP_W, W
    SUBLW   KEY_3
    BTFSC   STATUS, 2
    GOTO    KD_3
    
    MOVF    TEMP_W, W
    SUBLW   KEY_4
    BTFSC   STATUS, 2
    GOTO    KD_4
    
    MOVF    TEMP_W, W
    SUBLW   KEY_5
    BTFSC   STATUS, 2
    GOTO    KD_5
    
    MOVF    TEMP_W, W
    SUBLW   KEY_6
    BTFSC   STATUS, 2
    GOTO    KD_6
    
    MOVF    TEMP_W, W
    SUBLW   KEY_7
    BTFSC   STATUS, 2
    GOTO    KD_7
    
    MOVF    TEMP_W, W
    SUBLW   KEY_8
    BTFSC   STATUS, 2
    GOTO    KD_8
    
    MOVF    TEMP_W, W
    SUBLW   KEY_9
    BTFSC   STATUS, 2
    GOTO    KD_9
    
    ; Invalid key code, return 0xFF
    MOVLW   0xFF
    MOVWF   TEMP_W
    RETURN

KD_0:
    ; Return digit 0
    CLRF    TEMP_W
    RETURN
KD_1:
    MOVLW   1
    MOVWF   TEMP_W
    RETURN
KD_2:
    MOVLW   2
    MOVWF   TEMP_W
    RETURN
KD_3:
    MOVLW   3
    MOVWF   TEMP_W
    RETURN
KD_4:
    MOVLW   4
    MOVWF   TEMP_W
    RETURN
KD_5:
    MOVLW   5
    MOVWF   TEMP_W
    RETURN
KD_6:
    MOVLW   6
    MOVWF   TEMP_W
    RETURN
KD_7:
    MOVLW   7
    MOVWF   TEMP_W
    RETURN
KD_8:
    MOVLW   8
    MOVWF   TEMP_W
    RETURN
KD_9:
    MOVLW   9
    MOVWF   TEMP_W
    RETURN

;==============================================================================
; CONFIRM_INPUT - Validate and save entered temperature
;==============================================================================
CONFIRM_INPUT:
    banksel DIGIT_COUNT
    MOVF    DIGIT_COUNT, W
    BTFSC   STATUS, 2           ; Check if no digits entered
    GOTO    REJECT              ; No input, reject
    
    SUBLW   1
    BTFSC   STATUS, 2           ; Check if single digit
    GOTO    CONF_SINGLE         ; Process single digit
    
    ; Two digits entered: calculate value = DIGIT1 * 10 + DIGIT2
    banksel TEMP_DIGIT1
    MOVF    TEMP_DIGIT1, W
    banksel CALC_TEMP
    MOVWF   CALC_TEMP           ; CALC_TEMP = first digit (x)
    
    ; Multiply by 10 using shifts: x*10 = x*8 + x*2
    ; First calculate x*2 and save it
    BCF     STATUS, 0           ; Clear carry before shift
    RLF     CALC_TEMP, F        ; CALC_TEMP = x*2
    MOVF    CALC_TEMP, W        ; W = x*2
    banksel DELAY_CNT1
    MOVWF   DELAY_CNT1          ; Save x*2 for later
    
    ; Now calculate x*8 (continue from x*2)
    banksel CALC_TEMP
    RLF     CALC_TEMP, F        ; CALC_TEMP = x*4
    RLF     CALC_TEMP, F        ; CALC_TEMP = x*8
    
    ; Add x*2 to get x*10
    banksel DELAY_CNT1
    MOVF    DELAY_CNT1, W       ; W = x*2
    banksel CALC_TEMP
    ADDWF   CALC_TEMP, F        ; CALC_TEMP = x*8 + x*2 = x*10
    
    ; Add second digit to complete calculation
    banksel TEMP_DIGIT2
    MOVF    TEMP_DIGIT2, W
    banksel CALC_TEMP
    ADDWF   CALC_TEMP, F        ; CALC_TEMP = x*10 + second digit
    GOTO    CHECK_RANGE

CONF_SINGLE:
    ; Single digit entered, use as-is
    banksel TEMP_DIGIT1
    MOVF    TEMP_DIGIT1, W
    banksel CALC_TEMP
    MOVWF   CALC_TEMP

CHECK_RANGE:
    ; Validate temperature range: 10 <= value <= 50
    banksel CALC_TEMP
    MOVF    CALC_TEMP, W
    SUBLW   9                   ; 9 - W, check if W <= 9
    BTFSC   STATUS, 0
    GOTO    REJECT              ; Value < 10, reject
    
    banksel CALC_TEMP
    MOVF    CALC_TEMP, W
    SUBLW   50                  ; 50 - W, check if W <= 50
    BTFSS   STATUS, 0
    GOTO    REJECT              ; Value > 50, reject
    
    ; Valid temperature - save to desired temperature
    banksel CALC_TEMP
    MOVF    CALC_TEMP, W
    banksel DESIRED_TEMP_INT
    MOVWF   DESIRED_TEMP_INT    ; Save integer part
    
    banksel TEMP_FRAC
    MOVF    TEMP_FRAC, W
    banksel DESIRED_TEMP_FRAC
    MOVWF   DESIRED_TEMP_FRAC   ; Save fractional part
    
    ; Exit input mode successfully
    banksel INPUT_MODE
    CLRF    INPUT_MODE          ; Clear input mode flag
    
    ; Indicate success with green LED
    banksel PORTC
    BCF     PORTC, 3            ; Turn off blue LED
    BSF     PORTC, 4            ; Turn on green LED
    CALL    DELAY_500MS         ; Brief success indication
    BCF     PORTC, 4            ; Turn off green LED
    
    ; Show dash
    banksel PORTD
    MOVLW   0x40
    MOVWF   PORTD
    
    CALL    INIT_VARIABLES
    RETURN

REJECT:
    ; Flash red LED twice to indicate invalid input
    banksel PORTC
    BSF     PORTC, 5            ; Red LED ON
    CALL    DELAY_500MS
    BCF     PORTC, 5            ; Red LED OFF
    CALL    DELAY_500MS
    BSF     PORTC, 5            ; Red LED ON
    CALL    DELAY_500MS
    BCF     PORTC, 5            ; Red LED OFF
    
    ; Clear all input variables and exit input mode
    banksel INPUT_MODE
    CLRF    INPUT_MODE          ; Clear input mode flag
    
    banksel DIGIT_COUNT
    CLRF    DIGIT_COUNT
    CLRF    TEMP_DIGIT1
    CLRF    TEMP_DIGIT2
    CLRF    TEMP_FRAC
    CLRF    HAS_DECIMAL
    
    ; Turn off blue LED
    banksel PORTC
    BCF     PORTC, 3
    
    banksel PORTD
    MOVLW   0x79
    MOVWF   PORTD
    RETURN

;==============================================================================
; DISPLAY_DIGIT - Show digit on 7-segment display during input mode
;==============================================================================
DISPLAY_DIGIT:
    banksel TEMP_REG
    MOVWF   TEMP_REG            ; Save digit value
    
    ; Check which digit (0-9) and branch to appropriate segment code
    MOVF    TEMP_REG, W
    SUBLW   0
    BTFSC   STATUS, 2
    GOTO    DD0                 ; Display 0
    
    MOVF    TEMP_REG, W
    SUBLW   1
    BTFSC   STATUS, 2
    GOTO    DD1
    
    MOVF    TEMP_REG, W
    SUBLW   2
    BTFSC   STATUS, 2
    GOTO    DD2
    
    MOVF    TEMP_REG, W
    SUBLW   3
    BTFSC   STATUS, 2
    GOTO    DD3
    
    MOVF    TEMP_REG, W
    SUBLW   4
    BTFSC   STATUS, 2
    GOTO    DD4
    
    MOVF    TEMP_REG, W
    SUBLW   5
    BTFSC   STATUS, 2
    GOTO    DD5
    
    MOVF    TEMP_REG, W
    SUBLW   6
    BTFSC   STATUS, 2
    GOTO    DD6
    
    MOVF    TEMP_REG, W
    SUBLW   7
    BTFSC   STATUS, 2
    GOTO    DD7
    
    MOVF    TEMP_REG, W
    SUBLW   8
    BTFSC   STATUS, 2
    GOTO    DD8
    
    GOTO    DD9

DD0:
    MOVLW   0x3F
    GOTO    DD_WR
DD1:
    MOVLW   0x06
    GOTO    DD_WR
DD2:
    MOVLW   0x5B
    GOTO    DD_WR
DD3:
    MOVLW   0x4F
    GOTO    DD_WR
DD4:
    MOVLW   0x66
    GOTO    DD_WR
DD5:
    MOVLW   0x6D
    GOTO    DD_WR
DD6:
    MOVLW   0x7D
    GOTO    DD_WR
DD7:
    MOVLW   0x07
    GOTO    DD_WR
DD8:
    MOVLW   0x7F
    GOTO    DD_WR
DD9:
    MOVLW   0x6F

DD_WR:
    banksel PORTD
    MOVWF   PORTD
    RETURN

;==============================================================================
; WAIT_KEY_RELEASE - Wait until key is released before continuing
;==============================================================================
WAIT_KEY_RELEASE:
    CALL    SCAN_KEYPAD
    banksel KEY_VALUE
    MOVLW   KEY_NONE
    SUBWF   KEY_VALUE, W
    BTFSS   STATUS, 2           ; Check if key released
    GOTO    WAIT_KEY_RELEASE    ; Still pressed, keep waiting
    RETURN

;==============================================================================
; DEBOUNCE_DELAY - Delay for keypad debouncing (~50ms)
;==============================================================================
DEBOUNCE_DELAY:
    MOVLW   55
    banksel DELAY_CNT1
    MOVWF   DELAY_CNT1          ; Outer loop counter
DEB_O:
    MOVLW   250
    MOVWF   DELAY_CNT2          ; Inner loop counter
DEB_I:
    NOP                         ; Small delay
    DECFSZ  DELAY_CNT2, F       ; Decrement inner counter
    GOTO    DEB_I
    DECFSZ  DELAY_CNT1, F       ; Decrement outer counter
    GOTO    DEB_O
    RETURN

;==============================================================================
; DELAY_50MS - 50 millisecond delay
;==============================================================================
DELAY_50MS:
    MOVLW   100
    banksel DELAY_CNT1
    MOVWF   DELAY_CNT1          ; Outer loop: 100 iterations
D50_O:
    MOVLW   244
    MOVWF   DELAY_CNT2          ; Inner loop: 244 iterations
D50_I:
    DECFSZ  DELAY_CNT2, F
    GOTO    D50_I
    DECFSZ  DELAY_CNT1, F
    GOTO    D50_O
    RETURN

;==============================================================================
; DELAY_5MS - 5 millisecond delay for display multiplexing refresh
;==============================================================================
DELAY_5MS:
    MOVLW   10
    banksel DELAY_CNT1
    MOVWF   DELAY_CNT1          ; Outer loop: 10 iterations
D5MS_O:
    MOVLW   244
    MOVWF   DELAY_CNT2          ; Inner loop: 244 iterations
D5MS_I:
    DECFSZ  DELAY_CNT2, F
    GOTO    D5MS_I
    DECFSZ  DELAY_CNT1, F
    GOTO    D5MS_O
    RETURN

;==============================================================================
; DELAY_500MS - 500 millisecond delay for LED feedback
;==============================================================================
DELAY_500MS:
    MOVLW   250
    banksel DELAY_CNT3
    MOVWF   DELAY_CNT3          ; Outermost loop: 250 iterations
D5_L1:
    MOVLW   200
    banksel DELAY_CNT1
    MOVWF   DELAY_CNT1          ; Middle loop: 200 iterations
D5_L2:
    MOVLW   10
    MOVWF   DELAY_CNT2          ; Inner loop: 10 iterations
D5_L3:
    NOP
    DECFSZ  DELAY_CNT2, F
    GOTO    D5_L3
    DECFSZ  DELAY_CNT1, F
    GOTO    D5_L2
    banksel DELAY_CNT3
    DECFSZ  DELAY_CNT3, F
    GOTO    D5_L1
    RETURN

;==============================================================================
; UPDATE_DISPLAY - Show values on 4-digit MUX 7-segment [R2.1.3-1]
; Single display: Used for keypad input feedback
; MUX display: Cycles through Desired Temp -> Ambient Temp -> Fan Speed
; Each mode displayed for ~2 seconds
;
; MUX Digit Select Pins:
;   D1 (tens)     -> RE0
;   D2 (ones)     -> RE1
;   D3 (fraction) -> RE2
;   D4 (mode)     -> RA4
;==============================================================================
UPDATE_DISPLAY:
    ; If in input mode, disable MUX display (single display shows input)
    banksel INPUT_MODE
    BTFSC   INPUT_MODE, 0
    GOTO    DISABLE_MUX_DISPLAY
    
    ; Increment display timer for automatic mode switching
    banksel DISPLAY_TIMER
    INCF    DISPLAY_TIMER, F
    
    ; Check if timer wrapped to 0 (every ~2.5 seconds)
    MOVF    DISPLAY_TIMER, W
    BTFSS   STATUS, 2           ; Z=1 if timer wrapped to 0
    GOTO    PREPARE_MUX_DATA    ; Timer not wrapped, continue with current mode    ; Timer not wrapped, continue with current mode
    
    ; Timer wrapped to 0 - switch to next display mode
    banksel DISPLAY_MODE
    INCF    DISPLAY_MODE, F     ; Increment mode (0->1->2->0...)
    
    ; Check if mode exceeded maximum (2), wrap to 0
    MOVF    DISPLAY_MODE, W
    SUBLW   2                   ; 2 - mode
    BTFSS   STATUS, 0           ; C=1 if mode <= 2
    CLRF    DISPLAY_MODE        ; Mode > 2, reset to 0

PREPARE_MUX_DATA:
    ; Prepare digit data based on current display mode
    banksel DISPLAY_MODE
    MOVF    DISPLAY_MODE, W
    
    BTFSC   STATUS, 2           ; Mode 0?
    GOTO    PREP_DESIRED_DATA   ; Show desired temperature
    
    SUBLW   1
    BTFSC   STATUS, 2           ; Mode 1?
    GOTO    PREP_AMBIENT_DATA   ; Show ambient temperature
    
    ; Mode 2: Show fan speed
    GOTO    PREP_FAN_DATA

PREP_DESIRED_DATA:
    ; Prepare desired temperature for display
    banksel DESIRED_TEMP_INT
    MOVF    DESIRED_TEMP_INT, W
    CALL    CALC_TENS_ONES      ; Split into tens and ones
    banksel DESIRED_TEMP_FRAC
    MOVF    DESIRED_TEMP_FRAC, W
    banksel MUX_DIGIT3
    MOVWF   MUX_DIGIT3          ; Store fractional part
    GOTO    DO_MUX_DISPLAY

PREP_AMBIENT_DATA:
    ; Prepare ambient temperature for display
    banksel AMBIENT_TEMP_INT
    MOVF    AMBIENT_TEMP_INT, W
    CALL    CALC_TENS_ONES      ; Split into tens and ones
    banksel AMBIENT_TEMP_FRAC
    MOVF    AMBIENT_TEMP_FRAC, W
    banksel MUX_DIGIT3
    MOVWF   MUX_DIGIT3          ; Store fractional part
    GOTO    DO_MUX_DISPLAY

PREP_FAN_DATA:
    ; Prepare fan speed for display
    banksel FAN_SPEED
    MOVF    FAN_SPEED, W
    CALL    CALC_TENS_ONES      ; Split into tens and ones
    banksel MUX_DIGIT3
    CLRF    MUX_DIGIT3          ; No fraction for fan speed
    GOTO    DO_MUX_DISPLAY

;----------------------------------------------------------------------
; CALC_TENS_ONES - Calculate tens and ones digits from a number
; Input: W = value to split (0-99)
; Output: MUX_DIGIT0 = tens, MUX_DIGIT1 = ones, MUX_DIGIT2 = 10 (decimal indicator)
;----------------------------------------------------------------------
CALC_TENS_ONES:
    banksel TEMP_REG
    MOVWF   TEMP_REG            ; Save input value
    CLRF    MUX_DIGIT0          ; Initialize tens digit to 0
    
    ; Divide by 10 using repeated subtraction to get tens
CTO_DIV10:
    MOVLW   10
    SUBWF   TEMP_REG, W         ; W = TEMP_REG - 10
    BTFSS   STATUS, 0           ; C=0 if result < 0 (TEMP_REG < 10)
    GOTO    CTO_DIV10_DONE      ; Done dividing
    MOVWF   TEMP_REG            ; TEMP_REG = TEMP_REG - 10
    INCF    MUX_DIGIT0, F       ; Increment tens counter
    GOTO    CTO_DIV10           ; Continue dividing

CTO_DIV10_DONE:
    ; TEMP_REG now contains the ones digit (remainder)
    MOVF    TEMP_REG, W
    banksel MUX_DIGIT1
    MOVWF   MUX_DIGIT1          ; Store ones digit
    
    MOVLW   10                  ; Special value indicating decimal point position
    MOVWF   MUX_DIGIT2
    
    RETURN

;----------------------------------------------------------------------
; DO_MUX_DISPLAY - Multiplex the 4 digits (displays one digit per call)
;----------------------------------------------------------------------
DO_MUX_DISPLAY:
    ; Turn off all digit select lines first to prevent ghosting
    banksel PORTE
    CLRF    PORTE               ; RE0-RE2 OFF (D1-D3)
    banksel PORTA
    BCF     PORTA, 4            ; Turn off D4 (RA4)
    
    ; Increment to next digit in sequence (0->1->2->3->0...)
    banksel CURRENT_DIGIT
    INCF    CURRENT_DIGIT, F    ; Move to next digit
    MOVF    CURRENT_DIGIT, W
    SUBLW   3                   ; 3 - current_digit
    BTFSS   STATUS, 0           ; C=0 if current_digit > 3
    CLRF    CURRENT_DIGIT       ; Reset to 0 if > 3
    
    ; Determine which digit to display based on current_digit
    banksel CURRENT_DIGIT
    MOVF    CURRENT_DIGIT, W
    
    BTFSC   STATUS, 2           ; Is current_digit = 0?
    GOTO    DISPLAY_MUX_D0      ; Display digit 0 (tens)
    
    SUBLW   1
    BTFSC   STATUS, 2           ; Is current_digit = 1?
    GOTO    DISPLAY_MUX_D1      ; Display digit 1 (ones with decimal)
    
    banksel CURRENT_DIGIT
    MOVF    CURRENT_DIGIT, W
    SUBLW   2
    BTFSC   STATUS, 2           ; Is current_digit = 2?
    GOTO    DISPLAY_MUX_D2      ; Display digit 2 (fraction)
    
    ; Must be digit 3 (mode indicator)
    GOTO    DISPLAY_MUX_D3

DISPLAY_MUX_D0:
    ; Display tens digit on D1 (controlled by RE0)
    banksel MUX_DIGIT0
    MOVF    MUX_DIGIT0, W
    CALL    GET_SEGMENT_CODE    ; Convert to 7-segment pattern
    banksel PORTD
    MOVWF   PORTD               ; Output to 7-segment display
    banksel PORTE
    BSF     PORTE, 0            ; Enable D1 (RE0)
    RETURN

DISPLAY_MUX_D1:
    ; Display ones digit with decimal point on D2 (controlled by RE1)
    banksel MUX_DIGIT1
    MOVF    MUX_DIGIT1, W
    CALL    GET_SEGMENT_CODE    ; Convert to 7-segment pattern
    IORLW   0x80                ; Add decimal point (bit 7)
    banksel PORTD
    MOVWF   PORTD               ; Output to 7-segment display
    banksel PORTE
    BSF     PORTE, 1            ; Enable D2 (RE1)
    RETURN

DISPLAY_MUX_D2:
    ; Display fraction digit on D3 (controlled by RE2)
    banksel MUX_DIGIT3
    MOVF    MUX_DIGIT3, W
    CALL    GET_SEGMENT_CODE    ; Convert to 7-segment pattern
    banksel PORTD
    MOVWF   PORTD               ; Output to 7-segment display
    banksel PORTE
    BSF     PORTE, 2            ; Enable D3 (RE2)
    RETURN

DISPLAY_MUX_D3:
    ; Display mode indicator on D4: 'd'=desired, 'A'=ambient, 'F'=fan
    banksel DISPLAY_MODE
    MOVF    DISPLAY_MODE, W
    
    BTFSC   STATUS, 2           ; Mode 0?
    GOTO    SHOW_MODE_D         ; Show 'd' for desired
    
    SUBLW   1
    BTFSC   STATUS, 2           ; Mode 1?
    GOTO    SHOW_MODE_A         ; Show 'A' for ambient
    
    ; Mode 2: Show 'F' for fan
    MOVLW   0x71                ; Segment code for 'F'
    GOTO    WRITE_MODE_DIGIT

SHOW_MODE_D:
    MOVLW   0x5E                ; Segment code for 'd'
    GOTO    WRITE_MODE_DIGIT

SHOW_MODE_A:
    MOVLW   0x77                ; Segment code for 'A'
    GOTO    WRITE_MODE_DIGIT

WRITE_MODE_DIGIT:
    banksel PORTD
    MOVWF   PORTD               ; Output to 7-segment display
    banksel PORTA
    BSF     PORTA, 4            ; Enable D4 (RA4)
    RETURN

;----------------------------------------------------------------------
; DISABLE_MUX_DISPLAY - Turn off MUX display during input mode
;----------------------------------------------------------------------
DISABLE_MUX_DISPLAY:
    banksel PORTE
    CLRF    PORTE               ; All digit selects off
    banksel PORTA
    BCF     PORTA, 4            ; D4 off (RA4)
    RETURN

;==============================================================================
; UART Communication Functions
;==============================================================================

;------------------------------------------------------------------------------
; UART_SEND_BYTE - Send one byte via UART serial port
; Input: W = byte to send
;------------------------------------------------------------------------------
UART_SEND_BYTE:
    banksel TXREG
    MOVWF   TXREG               ; Write byte to transmit register
    
    ; Wait for transmission to complete (check TXIF flag in PIR1)
UART_WAIT:
    banksel PIR1
    BTFSS   PIR1, 4             ; Check if TXIF=1 (transmit complete)
    GOTO    UART_WAIT           ; Wait until buffer ready
    
    RETURN

;------------------------------------------------------------------------------
; SEND_UART_MESSAGE - Send test message "D:25.0,A:22.5,F:50\r\n"
;------------------------------------------------------------------------------
SEND_UART_MESSAGE:
    MOVLW   'D'
    CALL    UART_SEND_BYTE
    MOVLW   ':'
    CALL    UART_SEND_BYTE
    MOVLW   '2'
    CALL    UART_SEND_BYTE
    MOVLW   '5'
    CALL    UART_SEND_BYTE
    MOVLW   '.'
    CALL    UART_SEND_BYTE
    MOVLW   '0'
    CALL    UART_SEND_BYTE
    MOVLW   ','
    CALL    UART_SEND_BYTE
    MOVLW   'A'
    CALL    UART_SEND_BYTE
    MOVLW   ':'
    CALL    UART_SEND_BYTE
    MOVLW   '2'
    CALL    UART_SEND_BYTE
    MOVLW   '2'
    CALL    UART_SEND_BYTE
    MOVLW   '.'
    CALL    UART_SEND_BYTE
    MOVLW   '5'
    CALL    UART_SEND_BYTE
    MOVLW   ','
    CALL    UART_SEND_BYTE
    MOVLW   'F'
    CALL    UART_SEND_BYTE
    MOVLW   ':'
    CALL    UART_SEND_BYTE
    MOVLW   '5'
    CALL    UART_SEND_BYTE
    MOVLW   '0'
    CALL    UART_SEND_BYTE
    MOVLW   0x0D                ; CR
    CALL    UART_SEND_BYTE
    MOVLW   0x0A                ; LF
    CALL    UART_SEND_BYTE
    RETURN

;------------------------------------------------------------------------------
; CHECK_UART_COMMAND - Check for incoming UART data and process commands
;------------------------------------------------------------------------------
CHECK_UART_COMMAND:
    banksel PIR1
    BTFSS   PIR1, 5             ; Check RCIF (bit 5) - receive flag
    RETURN                      ; No data received, return
    
    ; Data received, read it from receive buffer
    banksel RCREG
    MOVF    RCREG, W            ; Read received byte (auto-clears RCIF)
    banksel TEMP_W
    MOVWF   TEMP_W              ; Save command byte for processing
    
    ; Check SET commands FIRST (0x80-0xBF and 0xC0-0xFF)
    ; Check if W >= 0x80
    banksel TEMP_W
    MOVF    TEMP_W, W
    SUBLW   0x7F                ; 0x7F - W, C=1 if W <= 0x7F
    BTFSC   STATUS, 0           ; Skip if C=0 (W > 0x7F)
    GOTO    CHECK_GET_CMDS      ; W <= 0x7F, check GET commands
    
    ; W >= 0x80, check which SET range
    banksel TEMP_W
    MOVF    TEMP_W, W
    SUBLW   0xBF                ; 0xBF - W, C=1 if W <= 0xBF
    BTFSC   STATUS, 0           ; C=1 if W <= 0xBF
    GOTO    CMD_SET_DESIRED_FRAC ; 0x80 <= W <= 0xBF (10xxxxxx)
    
    ; W > 0xBF (W >= 0xC0), it's SET INT
    GOTO    CMD_SET_DESIRED_INT ; 0xC0 <= W <= 0xFF (11xxxxxx)

CHECK_GET_CMDS:
    ; Check GET commands (0x01-0x05)
    banksel TEMP_W
    MOVLW   0x01
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2           ; Z=1 if cmd = 0x01
    GOTO    CMD_GET_DESIRED_FRAC
    
    MOVLW   0x02
    banksel TEMP_W
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2
    GOTO    CMD_GET_DESIRED_INT
    
    MOVLW   0x03
    banksel TEMP_W
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2
    GOTO    CMD_GET_AMBIENT_FRAC
    
    MOVLW   0x04
    banksel TEMP_W
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2
    GOTO    CMD_GET_AMBIENT_INT
    
    MOVLW   0x05
    banksel TEMP_W
    SUBWF   TEMP_W, W
    BTFSC   STATUS, 2
    GOTO    CMD_GET_FAN_SPEED
    
    RETURN                      ; Unknown command

CMD_GET_DESIRED_FRAC:
    ; Return desired temperature fractional part
    banksel DESIRED_TEMP_FRAC
    MOVF    DESIRED_TEMP_FRAC, W
    CALL    UART_SEND_BYTE
    RETURN

CMD_GET_DESIRED_INT:
    ; Return desired temperature integer part
    banksel DESIRED_TEMP_INT
    MOVF    DESIRED_TEMP_INT, W
    CALL    UART_SEND_BYTE
    RETURN

CMD_GET_AMBIENT_FRAC:
    ; Return ambient temperature fractional part
    banksel AMBIENT_TEMP_FRAC
    MOVF    AMBIENT_TEMP_FRAC, W
    CALL    UART_SEND_BYTE
    RETURN

CMD_GET_AMBIENT_INT:
    ; Return ambient temperature integer part
    banksel AMBIENT_TEMP_INT
    MOVF    AMBIENT_TEMP_INT, W
    CALL    UART_SEND_BYTE
    RETURN

CMD_GET_FAN_SPEED:
    ; Return current fan speed (RPS)
    banksel FAN_SPEED
    MOVF    FAN_SPEED, W
    CALL    UART_SEND_BYTE
    RETURN

CMD_SET_DESIRED_FRAC:
    ; Set desired temperature fractional part from UART command
    banksel TEMP_W
    MOVF    TEMP_W, W
    ANDLW   0x3F                ; Extract lower 6 bits (0-63)
    banksel DESIRED_TEMP_FRAC
    MOVWF   DESIRED_TEMP_FRAC   ; Update fractional part
    RETURN

CMD_SET_DESIRED_INT:
    ; Set desired temperature integer part from UART command
    banksel TEMP_W
    MOVF    TEMP_W, W
    ANDLW   0x3F                ; Extract lower 6 bits (0-63)
    
    ; Validate minimum temperature (must be >= 10)
    SUBLW   9                   ; 9 - W, C=0 if W > 9
    BTFSC   STATUS, 0           ; C=1 means W <= 9
    RETURN                      ; Reject: temperature too low
    
    ; Check if value <= 50
    banksel TEMP_W
    MOVF    TEMP_W, W
    ANDLW   0x3F
    SUBLW   50                  ; 50 - W, C=1 if W <= 50
    BTFSS   STATUS, 0           ; C=0 means W > 50
    RETURN                      ; Reject: W > 50
    
    ; Value is valid (10-50), save it
    banksel TEMP_W
    MOVF    TEMP_W, W
    ANDLW   0x3F
    banksel DESIRED_TEMP_INT
    MOVWF   DESIRED_TEMP_INT
    RETURN

;----------------------------------------------------------------------
; GET_SEGMENT_CODE - Convert digit to 7-segment code
; Input: W = digit (0-9)
; Output: W = segment pattern
;----------------------------------------------------------------------
GET_SEGMENT_CODE:
    banksel TEMP_W
    MOVWF   TEMP_W
    
    MOVF    TEMP_W, W
    SUBLW   0
    BTFSC   STATUS, 2
    RETLW   0x3F                ; 0
    
    MOVF    TEMP_W, W
    SUBLW   1
    BTFSC   STATUS, 2
    RETLW   0x06                ; 1
    
    MOVF    TEMP_W, W
    SUBLW   2
    BTFSC   STATUS, 2
    RETLW   0x5B                ; 2
    
    MOVF    TEMP_W, W
    SUBLW   3
    BTFSC   STATUS, 2
    RETLW   0x4F                ; 3
    
    MOVF    TEMP_W, W
    SUBLW   4
    BTFSC   STATUS, 2
    RETLW   0x66                ; 4
    
    MOVF    TEMP_W, W
    SUBLW   5
    BTFSC   STATUS, 2
    RETLW   0x6D                ; 5
    
    MOVF    TEMP_W, W
    SUBLW   6
    BTFSC   STATUS, 2
    RETLW   0x7D                ; 6
    
    MOVF    TEMP_W, W
    SUBLW   7
    BTFSC   STATUS, 2
    RETLW   0x07                ; 7
    
    MOVF    TEMP_W, W
    SUBLW   8
    BTFSC   STATUS, 2
    RETLW   0x7F                ; 8
    
    RETLW   0x6F                ; 9

    END
