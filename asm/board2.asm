;=============================================================================
; INTEGRATED CURTAIN CONTROL SYSTEM
; Modules: Potentiometer + Step Motor + LCD + LDR
;==========================================Osman Gazi Yılmaz,Fatih Öztürk,Dilara Bardakcı

    PROCESSOR   16F877A
    #include    <xc.inc>
    
    CONFIG  FOSC = HS
    CONFIG  WDTE = OFF
    CONFIG  PWRTE = ON
    CONFIG  BOREN = ON
    CONFIG  LVP = OFF
    CONFIG  CPD = OFF
    CONFIG  WRT = OFF
    CONFIG  CP = OFF

;-----------------------------------------------------------------------------
; CONSTANTS
;-----------------------------------------------------------------------------
LCD_RS          EQU     4
LCD_EN          EQU     5
LCD_LINE1       EQU     0x80
LCD_LINE2       EQU     0xC0

;-----------------------------------------------------------------------------
; VARIABLES
;-----------------------------------------------------------------------------
DELAY_COUNT1    EQU     0x20
DELAY_COUNT2    EQU     0x21
DELAY_COUNT3    EQU     0x22

; Potentiometer
POT_ADC         EQU     0x23        ; Raw ADC value (0-255)
TARGET_POS      EQU     0x24        ; Target position % (0-100)

; LDR (Light Dependent Resistor)
LDR_ADC         EQU     0x25        ; Raw ADC value (0-255)

; Motor (Half-step: 0-7)
CURRENT_POS     EQU     0x26        ; Current position % (0-100)
STEP_IDX        EQU     0x2D        ; 0..7 pattern index (Half Step)
INNER_CNT       EQU     0x30        ; Loop counter for motor steps

; Display
TEMP_VAL        EQU     0x28        ; Temporary value for calculations
DIGIT_100       EQU     0x29        ; Hundreds digit for display
DIGIT_10        EQU     0x2A        ; Tens digit for display
DIGIT_1         EQU     0x2B        ; Ones digit for display

; Conversion temporaries
MULT_A          EQU     0x2C        ; Multiplication accumulator
RESULT_L        EQU     0x2E        ; Result low byte
RESULT_H        EQU     0x2F        ; Result high byte
DIV_COUNT       EQU     0x31        ; Division/shift counter
       
; UART data
CURT_L          EQU     0x32        ; Desired curtain low (fractional 0-9)
CURT_H          EQU     0x33        ; Desired curtain high (integral 0-100)
LIGHT_L         EQU     0x34        ; Light low (fractional 0-9)
LIGHT_H         EQU     0x35        ; Light high (integral 0-255)

UART_RX         EQU     0x36        ; Received command byte buffer
UART_OVERRIDE   EQU     0x37        ; 0 = pot/LDR control, 1 = UART control

SUBSTEP         EQU     0x38        ; 0..19 (half-step counter within 1%)
POT_LAST        EQU     0x39        ; Last read pot value (0-255) for change detection
SAVED_CURT_H    EQU     0x3A        ; UART value saved (restored in auto mode)
SAVED_CURT_L    EQU     0x3B        ; UART fractional value saved


;-----------------------------------------------------------------------------
    PSECT   resetVec,class=CODE,delta=2
resetVec:
    GOTO    START

;-----------------------------------------------------------------------------
    PSECT   code,class=CODE,delta=2

START:
    ; Initialize POT_LAST to 0xFF to force initial pot reading
    MOVLW   0xFF
    MOVWF   POT_LAST
    
    ; Clear UART override flag (0 = manual control via pot/LDR)
    CLRF    UART_OVERRIDE

    ; Initialize substep counter to 0
    CLRF    SUBSTEP
    
    ; Configure ports
    BANKSEL TRISB
    CLRF    TRISB           ; PORTB output (LCD data)
    
    BANKSEL TRISD  
    BCF     TRISD,4         ; RD4 output (LCD RS)
    BCF     TRISD,5         ; RD5 output (LCD EN)
    
    BANKSEL TRISC
    MOVLW   0x80     ; RC7=1 input (RX), RC6..RC0=0 output
    MOVWF   TRISC

    
    BANKSEL TRISA
    BSF     TRISA,0         ; RA0 input (Potentiometer)
    BSF     TRISA,1         ; RA1 input (LDR)
    
    ; Configure ADC for 2 channels
    BANKSEL ADCON1
    MOVLW   0x04            ; Left justified, AN0-AN4 analog, others digital
    MOVWF   ADCON1
    
    BANKSEL ADCON0
    MOVLW   0x81            ; Channel 0 selected, ADC module enabled
    MOVWF   ADCON0
    
    ; Clear all output ports to safe state
    BANKSEL PORTB
    CLRF    PORTB           ; Clear LCD data lines
    CLRF    PORTD           ; Clear LCD control lines
    CLRF    PORTC           ; Clear motor control lines
    
    ; Initialize control variables to default state
    CLRF    UART_OVERRIDE   ; Start in manual mode
    CLRF    CURRENT_POS     ; Curtain starts at 0%
    CLRF    TARGET_POS      ; Target position at 0%
    CLRF    STEP_IDX        ; Motor step index at 0
    
    ; Initialize LCD display
    CALL    DELAY_20MS      ; Wait for LCD power-up
    CALL    LCD_INIT        ; Configure LCD
    
    ; Show initial screen labels
    CALL    SHOW_LABELS     ; Display "Cur:" and "LDR:" labels
    CALL    UART_INIT       ; Initialize UART communication


;-----------------------------------------------------------------------------
; MAIN LOOP
; Continuously monitors sensors and controls curtain
;-----------------------------------------------------------------------------
MAIN_LOOP:
    ; 1. Read light sensor to determine mode
    CALL    READ_LDR
    
    ; 2. Check for incoming UART commands
    CALL    UART_SERVICE

    ; 3. Determine mode based on light level
    MOVF    LDR_ADC,W
    SUBLW   49                  ; W = 49 - LDR (threshold comparison)
    BTFSS   STATUS,0            ; If C=1, LDR<=49 (dark), go to auto mode
    GOTO    MANUAL_MODE         ; Otherwise LDR>=50 (bright), manual mode
    
AUTOMATIC_MODE:
    ; LDR < 50 (dark): Automatic control, close curtain completely
    ; Force curtain to 100% closed position
    BANKSEL TARGET_POS
    MOVLW   100
    MOVWF   TARGET_POS          ; Set motor target to 100%
    
    ; Display 100.0% in GUI
    ; Note: SAVED_CURT_H/L preserves user's manual setting for mode return
    BANKSEL CURT_H
    MOVLW   100
    MOVWF   CURT_H              ; Set display to 100%
    BANKSEL CURT_L
    CLRF    CURT_L              ; Set decimal to 0
    GOTO    CONTROL_MOTOR       ; Execute motor control
    
MANUAL_MODE:
    ; LDR >= 50 (bright): Manual control mode
    ; Read current potentiometer position
    CALL    READ_POT

    ;----------------------------------------------------------
    ; PRIORITY: If UART value received (UART_OVERRIDE=1), apply it first
    ; Then switch to pot control. If pot changes, resume normal operation.
    ;----------------------------------------------------------

    ; Check if UART override is active
    BANKSEL UART_OVERRIDE
    MOVF    UART_OVERRIDE,W
    BTFSC   STATUS,2            ; Z=1 means UART_OVERRIDE=0 (no UART control)
    GOTO    CHECK_POT           ; No UART override, check potentiometer
    
    ; UART_OVERRIDE=1: Load saved UART values and apply to motor
    BANKSEL SAVED_CURT_H
    MOVF    SAVED_CURT_H,W
    BANKSEL CURT_H
    MOVWF   CURT_H              ; Restore integral part
    BANKSEL TARGET_POS
    MOVWF   TARGET_POS          ; Set as motor target
    
    BANKSEL SAVED_CURT_L
    MOVF    SAVED_CURT_L,W
    BANKSEL CURT_L
    MOVWF   CURT_L              ; Restore fractional part
    
    ; Update POT_LAST to current pot reading
    ; This allows pot changes to override UART control seamlessly
    BANKSEL POT_ADC
    MOVF    POT_ADC,W
    BANKSEL POT_LAST
    MOVWF   POT_LAST
    
    ; Clear UART override flag (value has been applied)
    BANKSEL UART_OVERRIDE
    CLRF    UART_OVERRIDE
    
    GOTO    CONTROL_MOTOR       ; Execute motor control

CHECK_POT:
    ; No UART override, check if potentiometer has changed
    ; Compare current and last pot readings using XOR
    BANKSEL POT_ADC
    MOVF    POT_ADC,W
    BANKSEL POT_LAST
    XORWF   POT_LAST,W          ; W = POT_ADC XOR POT_LAST (0 if same)
    BTFSC   STATUS,2            ; Z=1 means values are equal (no change)
    GOTO    CONTROL_MOTOR       ; Pot unchanged, skip recalculation
    
    ; Potentiometer has changed - save new value
    BANKSEL POT_ADC
    MOVF    POT_ADC,W
    BANKSEL POT_LAST
    MOVWF   POT_LAST            ; Update last pot value


DO_POT_CALC:
    ; Convert pot ADC reading (0-255) to percentage (0-100)
    CALL    CONVERT_POT_TO_PERCENT

    ; Update GUI display with new target position
    BANKSEL TARGET_POS
    MOVF    TARGET_POS,W
    BANKSEL CURT_H
    MOVWF   CURT_H              ; Set curtain high byte (0-100)

    ; ----------------------------------------------------------
    ; Calculate fractional part: CURT_L = (POT_ADC * 10) / 256
    ; Maps POT_ADC (0-255) to decimal digit (0-9)
    ; Algorithm: subtract 26 repeatedly to get decimal value
    ; ----------------------------------------------------------
    BANKSEL POT_ADC
    MOVF    POT_ADC,W
    BANKSEL TEMP_VAL
    MOVWF   TEMP_VAL            ; Copy POT_ADC for calculation

    BANKSEL CURT_L
    CLRF    CURT_L              ; Initialize decimal counter (0-9)

CURT_DEC_LOOP:
    ; Check if TEMP_VAL >= 26 (since 256/10 ≈ 25.6)
    MOVLW   26
    SUBWF   TEMP_VAL,W
    BTFSS   STATUS,0            ; C=0 means TEMP_VAL < 26, exit loop
    GOTO    CURT_DEC_DONE

    ; Subtract 26 from TEMP_VAL
    MOVLW   26
    SUBWF   TEMP_VAL,F

    ; Increment decimal digit
    BANKSEL CURT_L
    INCF    CURT_L,F
    GOTO    CURT_DEC_LOOP       ; Continue loop

CURT_DEC_DONE:
    ; Safety check: if result is 10, set to 9 (rare edge case)
    BANKSEL CURT_L
    MOVF    CURT_L,W
    XORLW   10                  ; Check if equals 10
    BTFSS   STATUS,2
    GOTO    CURT_DEC_OK         ; Not 10, value is valid

    MOVLW   9
    MOVWF   CURT_L              ; Clamp to maximum value 9

CURT_DEC_OK:

CONTROL_MOTOR:
    ; 3. Execute curtain motor control with smooth half-stepping
    CALL    CURTAIN_CONTROL
    
    ; 4. Update LCD display with current values
    CALL    UPDATE_DISPLAY
    
    ; 5. Return to main loop for continuous monitoring
    GOTO    MAIN_LOOP

;-----------------------------------------------------------------------------
; CURTAIN_CONTROL (HALF-STEP: 20 half-steps = 1%)
; Controls stepper motor with half-stepping for smooth curtain movement
; Each 1% position change requires 20 half-steps
;-----------------------------------------------------------------------------
CURTAIN_CONTROL:
    ; Check if target position reached
    MOVF    TARGET_POS,W
    SUBWF   CURRENT_POS,W
    BTFSC   STATUS,2            ; Z=1 means equal, no movement needed
    RETURN                      ; Already at target, exit

    ; Determine rotation direction
    ; If Target > Current -> CCW rotation (closing curtain)
    ; If Target < Current -> CW rotation (opening curtain)
    MOVF    TARGET_POS,W
    SUBWF   CURRENT_POS,W
    BTFSC   STATUS,0            ; C=1 means Current >= Target
    GOTO    DO_CW               ; Open curtain (decrease position)

DO_CCW:
    ; Close curtain: 1% increase = 20 half-steps Counter-Clockwise
    MOVLW   20
    MOVWF   INNER_CNT           ; Set loop counter for 20 steps
    
LOOP_CCW:
    ; Execute one CCW half-step
    CALL    MOTOR_STEP_CCW

    ; Check for incoming UART commands during movement
    ; This keeps GUI responsive while motor is running
    CALL    UART_SERVICE

    ; Update LCD every 2 half-steps for smooth visual feedback
    ; SUBSTEP bit0=0 means even number (0,2,4...18)
    BANKSEL SUBSTEP
    BTFSC   SUBSTEP,0           ; If odd (bit0=1), skip LCD update
    GOTO    CCW_SKIP_LCD
    CALL    UPDATE_DISPLAY      ; Update display with CURRENT_POS + SUBSTEP/2
CCW_SKIP_LCD:

    ; Continue loop until all 20 steps completed
    DECFSZ  INNER_CNT,F
    GOTO    LOOP_CCW

    ; 1% movement complete, increment position
    INCF    CURRENT_POS,F
    RETURN

DO_CW:
    ; Open curtain: 1% decrease = 20 half-steps Clockwise
    MOVLW   20
    MOVWF   INNER_CNT           ; Set loop counter for 20 steps
    
LOOP_CW:
    ; Execute one CW half-step
    CALL    MOTOR_STEP_CW

    ; Check for incoming UART commands during movement
    ; Maintains GUI responsiveness during motor operation
    CALL    UART_SERVICE

    ; Update LCD every 2 half-steps
    BANKSEL SUBSTEP
    BTFSC   SUBSTEP,0           ; If odd, skip LCD update
    GOTO    CW_SKIP_LCD
    CALL    UPDATE_DISPLAY_DEC  ; Special update for decreasing direction
CW_SKIP_LCD:

    ; Continue loop until all 20 steps completed
    DECFSZ  INNER_CNT,F
    GOTO    LOOP_CW

    ; 1% movement complete, decrement position
    DECF    CURRENT_POS,F
    RETURN


;-----------------------------------------------------------------------------
; MOTOR STEP (HALF-STEP 0-7)
; Implements half-stepping sequence for smooth motor operation
;-----------------------------------------------------------------------------
MOTOR_STEP_CW:
    ; Output current step pattern to motor
    CALL    MOTOR_OUTPUT_PATTERN
    ; Wait for motor coils to stabilize
    CALL    MOTOR_DELAY
    
    ; Increment substep counter (0-19, resets after 20)
    BANKSEL SUBSTEP
    INCF    SUBSTEP,F
    MOVLW   20
    SUBWF   SUBSTEP,W
    BTFSS   STATUS,2            ; Check if SUBSTEP == 20
    GOTO    SUBSTEP_OK_CW
    CLRF    SUBSTEP             ; Reset substep counter
SUBSTEP_OK_CW:

    ; Increment step index (0-7 sequence)
    INCF    STEP_IDX,F
    MOVLW   8
    SUBWF   STEP_IDX,W
    BTFSS   STATUS,2            ; Check if STEP_IDX == 8
    RETURN
    CLRF    STEP_IDX            ; Wrap around to 0
    RETURN

MOTOR_STEP_CCW:
    ; Output current step pattern to motor
    CALL    MOTOR_OUTPUT_PATTERN
    ; Wait for motor coils to stabilize
    CALL    MOTOR_DELAY
    
    ; Increment substep counter (0-19, resets after 20)
    BANKSEL SUBSTEP
    INCF    SUBSTEP,F
    MOVLW   20
    SUBWF   SUBSTEP,W
    BTFSS   STATUS,2            ; Check if SUBSTEP == 20
    GOTO    SUBSTEP_OK_CCW
    CLRF    SUBSTEP             ; Reset substep counter
SUBSTEP_OK_CCW:

    ; Decrement step index (7-0 sequence for CCW)
    MOVF    STEP_IDX,F
    BTFSC   STATUS,2            ; Check if STEP_IDX == 0
    GOTO    WRAP_TO_7
    DECF    STEP_IDX,F          ; Decrement step index
    RETURN
WRAP_TO_7:
    MOVLW   7
    MOVWF   STEP_IDX            ; Wrap around to 7
    RETURN

;-----------------------------------------------------------------------------
; MOTOR OUTPUT PATTERN (HALF-STEP 0-7)
; Half-step sequence for bipolar stepper motor:
; Step 0:0001, 1:0011, 2:0010, 3:0110, 4:0100, 5:1100, 6:1000, 7:1001
;-----------------------------------------------------------------------------
MOTOR_OUTPUT_PATTERN:
    BANKSEL PORTC
    
    ; Test for each step index value and jump to corresponding pattern
    MOVF    STEP_IDX,W
    SUBLW   0
    BTFSC   STATUS,2
    GOTO    PAT_0               ; STEP_IDX == 0
    
    MOVF    STEP_IDX,W
    SUBLW   1
    BTFSC   STATUS,2
    GOTO    PAT_1
    
    MOVF    STEP_IDX,W
    SUBLW   2
    BTFSC   STATUS,2
    GOTO    PAT_2

    MOVF    STEP_IDX,W
    SUBLW   3
    BTFSC   STATUS,2
    GOTO    PAT_3

    MOVF    STEP_IDX,W
    SUBLW   4
    BTFSC   STATUS,2
    GOTO    PAT_4

    MOVF    STEP_IDX,W
    SUBLW   5
    BTFSC   STATUS,2
    GOTO    PAT_5

    MOVF    STEP_IDX,W
    SUBLW   6
    BTFSC   STATUS,2
    GOTO    PAT_6

    GOTO    PAT_7               ; Default to step 7

PAT_0:                          ; Step 0: Coil pattern 0001
    MOVLW   0x01
    MOVWF   PORTC
    RETURN
PAT_1:                          ; Step 1: Coil pattern 0011
    MOVLW   0x03
    MOVWF   PORTC
    RETURN
PAT_2:                          ; Step 2: Coil pattern 0010
    MOVLW   0x02
    MOVWF   PORTC
    RETURN
PAT_3:                          ; Step 3: Coil pattern 0110
    MOVLW   0x06
    MOVWF   PORTC
    RETURN
PAT_4:                          ; Step 4: Coil pattern 0100
    MOVLW   0x04
    MOVWF   PORTC
    RETURN
PAT_5:                          ; Step 5: Coil pattern 1100
    MOVLW   0x0C
    MOVWF   PORTC
    RETURN
PAT_6:                          ; Step 6: Coil pattern 1000
    MOVLW   0x08
    MOVWF   PORTC
    RETURN
PAT_7:                          ; Step 7: Coil pattern 1001
    MOVLW   0x09
    MOVWF   PORTC
    RETURN

MOTOR_DELAY:
    ; Delay between motor steps for proper coil energization
    MOVLW   3
    MOVWF   DELAY_COUNT1
MD_OUTER:
    MOVLW   255
    MOVWF   DELAY_COUNT2
MD_INNER:
    DECFSZ  DELAY_COUNT2,F
    GOTO    MD_INNER
    DECFSZ  DELAY_COUNT1,F
    GOTO    MD_OUTER
    RETURN

;-----------------------------------------------------------------------------
; UPDATE_DISPLAY
; Updates LCD with current curtain position and light level
; Format: Line 1: "Cur:%XXX.X" Line 2: "LDR:XXX.X"
;-----------------------------------------------------------------------------
UPDATE_DISPLAY:
    ; Line 1: Update curtain position "Cur:%XXX.X"
    MOVLW   LCD_LINE1 + 5       ; Position cursor after "Cur:%"
    CALL    LCD_CMD
    MOVF    CURRENT_POS,W       ; Get current position (0-100)
    CALL    DISPLAY_NUMBER      ; Display 3-digit number

    ; Display decimal point
    MOVLW   '.'
    CALL    LCD_CHR
    
    ; Check if motor has stopped (CURRENT_POS == TARGET_POS)
    BANKSEL TARGET_POS
    MOVF    TARGET_POS,W
    BANKSEL CURRENT_POS
    SUBWF   CURRENT_POS,W
    BTFSC   STATUS,2            ; Z=1 means stopped
    GOTO    DEC_FROM_CURTL      ; Use stored CURT_L value

    ; Motor moving: calculate decimal from SUBSTEP/2
    BANKSEL SUBSTEP
    MOVF    SUBSTEP,W
    BANKSEL TEMP_VAL
    MOVWF   TEMP_VAL
    BCF     STATUS,0            ; Clear carry for right shift
    RRF     TEMP_VAL,F          ; TEMP_VAL = SUBSTEP/2 (0-9)
    MOVF    TEMP_VAL,W
    ADDLW   '0'                 ; Convert to ASCII
    CALL    LCD_CHR
    GOTO    DEC_DONE

DEC_FROM_CURTL:
    ; Motor stopped: display stored decimal value
    ; Special case: if position is 100%, decimal must be 0
    BANKSEL CURRENT_POS
    MOVF    CURRENT_POS,W
    XORLW   100                 ; Check if == 100
    BTFSS   STATUS,2
    GOTO    NORMAL_DEC

    ; Position is 100%, show .0
    MOVLW   '0'
    CALL    LCD_CHR
    RETURN

NORMAL_DEC:
    ; Display fractional part from CURT_L
    BANKSEL CURT_L
    MOVF    CURT_L,W
    ADDLW   '0'                 ; Convert to ASCII
    CALL    LCD_CHR

DEC_DONE:

    ; Line 2: Update light level "LDR:XXX.X"
    MOVLW   LCD_LINE2 + 4       ; Position cursor after "LDR:"
    CALL    LCD_CMD

    BANKSEL LIGHT_H
    MOVF    LIGHT_H,W           ; Get light integral value
    CALL    DISPLAY_NUMBER      ; Display 3-digit number

    ; Display decimal point
    MOVLW   '.'
    CALL    LCD_CHR

    ; Display fractional digit
    BANKSEL LIGHT_L
    MOVF    LIGHT_L,W
    ADDLW   '0'                 ; Convert to ASCII
    CALL    LCD_CHR

    RETURN

;-----------------------------------------------------------------------------
; READ_POT - Read potentiometer on analog input (Channel 0)
; Reads 8-bit ADC value from potentiometer for manual curtain control
;-----------------------------------------------------------------------------
READ_POT:
    ; Select ADC Channel 0 for potentiometer
    BANKSEL ADCON0
    MOVLW   0x81            ; Channel 0, ADC enabled
    MOVWF   ADCON0
    
    ; Wait for channel multiplexer to settle
    CALL    DELAY_500US
    
    ; Start ADC conversion
    BSF     ADCON0,2        ; Set GO/DONE bit
    
    ; Acquisition time delay (minimum 20 instruction cycles)
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    
WAIT_POT:
    ; Poll for conversion completion
    BTFSC   ADCON0,2        ; Wait while GO/DONE = 1
    GOTO    WAIT_POT
    
    ; Read 8-bit result from ADRESH (left-justified mode)
    BANKSEL ADRESH
    MOVF    ADRESH,W        ; W = ADC result (0-255)
    BANKSEL PORTB
    MOVWF   POT_ADC         ; Store in POT_ADC variable
    
    RETURN
    
;-----------------------------------------------------------------------------
; UPDATE_DISPLAY_DEC
; Special display update for CW movement (position decreasing)
; Shows: integer = CURRENT_POS - 1, decimal = 9 - (SUBSTEP/2)
; This provides smooth countdown animation during opening
;-----------------------------------------------------------------------------
UPDATE_DISPLAY_DEC:
    ; Line 1: "Cur:%XXX.X"
    MOVLW   LCD_LINE1 + 5       ; Position cursor after "Cur:%"
    CALL    LCD_CMD

    ; Display integer = CURRENT_POS - 1 (because moving down)
    BANKSEL CURRENT_POS
    MOVF    CURRENT_POS,W
    ADDLW   0xFF                ; W = CURRENT_POS - 1 (add -1)
    CALL    DISPLAY_NUMBER

    ; Display decimal point
    MOVLW   '.'
    CALL    LCD_CHR

    ; Check if motor has stopped
    BANKSEL TARGET_POS
    MOVF    TARGET_POS,W
    BANKSEL CURRENT_POS
    SUBWF   CURRENT_POS,W
    BTFSC   STATUS,2            ; Z=1 means stopped
    GOTO    DEC2_FROM_CURTL

    ; Motor moving: decimal = 9 - (SUBSTEP/2)
    ; This creates countdown effect: 9,8,7...1,0
    BANKSEL SUBSTEP
    MOVF    SUBSTEP,W
    BANKSEL TEMP_VAL
    MOVWF   TEMP_VAL
    BCF     STATUS,0            ; Clear carry for shift
    RRF     TEMP_VAL,F          ; TEMP_VAL = SUBSTEP/2
    MOVF    TEMP_VAL,W
    SUBLW   9                   ; W = 9 - SUBSTEP/2
    ADDLW   '0'                 ; Convert to ASCII
    CALL    LCD_CHR
    GOTO    DEC2_DONE

DEC2_FROM_CURTL:
    ; Motor stopped: display stored CURT_L value
    BANKSEL CURT_L
    MOVF    CURT_L,W
    ADDLW   '0'                 ; Convert to ASCII
    CALL    LCD_CHR

DEC2_DONE:
    
    ; Line 2: Update light level (same as normal update)
    MOVLW   LCD_LINE2 + 4
    CALL    LCD_CMD

    BANKSEL LIGHT_H
    MOVF    LIGHT_H,W
    CALL    DISPLAY_NUMBER

    MOVLW   '.'
    CALL    LCD_CHR

    BANKSEL LIGHT_L
    MOVF    LIGHT_L,W
    ADDLW   '0'
    CALL    LCD_CHR



;-----------------------------------------------------------------------------
; READ_LDR - Read LDR sensor (Channel 1)
;-----------------------------------------------------------------------------
READ_LDR:
    ; Select Channel 1
    BANKSEL ADCON0
    MOVLW   0x89            ; Channel 1
    MOVWF   ADCON0
    
    ; Channel settling delay
    CALL    DELAY_500US
    
    ; Start conversion
    BSF     ADCON0,2
    
    ; Acquisition delay
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    NOP
    
WAIT_LDR:
    BTFSC   ADCON0,2
    GOTO    WAIT_LDR
    
    BANKSEL ADRESH
    MOVF    ADRESH,W        ; W = ADRESH (0..255)
    SUBLW   255             ; W = 255 - W   (invert)
    BANKSEL LDR_ADC
    MOVWF   LDR_ADC


    ; LIGHT_H = LDR_ADC
    BANKSEL LIGHT_H
    MOVF    LDR_ADC,W
    MOVWF   LIGHT_H

    ; LIGHT_L = (LDR_ADC * 10) / 256  -> 0..9
    BANKSEL LDR_ADC
    MOVF    LDR_ADC,W
    BANKSEL TEMP_VAL
    MOVWF   TEMP_VAL

    BANKSEL LIGHT_L
    CLRF    LIGHT_L

LDR_DEC_LOOP:
    MOVLW   26
    SUBWF   TEMP_VAL,W
    BTFSS   STATUS,0
    GOTO    LDR_DEC_DONE

    MOVLW   26
    SUBWF   TEMP_VAL,F
    INCF    LIGHT_L,F
    GOTO    LDR_DEC_LOOP

LDR_DEC_DONE:
    ; Special case: if LDR_ADC = 255, show 255.0 (decimal = 0)
    BANKSEL LDR_ADC
    MOVF    LDR_ADC,W
    XORLW   255
    BTFSS   STATUS,2        ; Z=1 if LDR_ADC == 255
    GOTO    LDR_NOT_MAX

    ; Set decimal to 0 for maximum value
    BANKSEL LIGHT_L
    CLRF    LIGHT_L
    GOTO    LDR_DEC_OK

LDR_NOT_MAX:
    ; Safety check: if result is 10, clamp to 9
    BANKSEL LIGHT_L
    MOVF    LIGHT_L,W
    XORLW   10
    BTFSS   STATUS,2
    GOTO    LDR_DEC_OK
    MOVLW   9
    MOVWF   LIGHT_L         ; Clamp to 9

LDR_DEC_OK:
    RETURN


;-----------------------------------------------------------------------------
; CONVERT_POT_TO_PERCENT - Convert POT_ADC (0-255) to TARGET_POS (0-100%)
; Algorithm: Result = (POT_ADC * 100) / 256
; Implementation: Multiply by 100 using bit shifts: 100 = 64 + 32 + 4
;-----------------------------------------------------------------------------
CONVERT_POT_TO_PERCENT:
    MOVF    POT_ADC,W
    MOVWF   TEMP_VAL        ; Save input value
    
    ; Initialize 16-bit result to zero
    CLRF    RESULT_H
    CLRF    RESULT_L
    
    ; Step 1: Calculate (ADC * 64) using 6 left shifts
    MOVF    TEMP_VAL,W
    MOVWF   RESULT_L
    CLRF    RESULT_H
    
    MOVLW   6               ; Shift left 6 times (multiply by 64)
    MOVWF   DIV_COUNT
SHIFT_64:
    BCF     STATUS,0        ; Clear carry before shift
    RLF     RESULT_L,F      ; Shift low byte left
    RLF     RESULT_H,F      ; Shift high byte left with carry
    DECFSZ  DIV_COUNT,F
    GOTO    SHIFT_64
    
    ; Save (64 * ADC) result temporarily
    MOVF    RESULT_L,W
    MOVWF   MULT_A          ; Store low byte
    MOVF    RESULT_H,W
    MOVWF   RESULT_L        ; Store high byte (reusing RESULT_L)
    
    ; Step 2: Calculate (ADC * 32) and add to previous result
    MOVF    TEMP_VAL,W
    MOVWF   RESULT_H        ; Reuse RESULT_H for new calculation
    CLRF    DIV_COUNT       ; Temporary high byte
    
    MOVLW   5               ; Shift left 5 times (multiply by 32)
    MOVWF   DELAY_COUNT3
SHIFT_32:
    BCF     STATUS,0        ; Clear carry before shift
    RLF     RESULT_H,F      ; Shift low byte
    RLF     DIV_COUNT,F     ; Shift high byte with carry
    DECFSZ  DELAY_COUNT3,F
    GOTO    SHIFT_32
    
    ; Add (ADC * 32) to (ADC * 64)
    MOVF    RESULT_H,W
    ADDWF   MULT_A,F        ; Add low bytes
    BTFSC   STATUS,0        ; Check for carry
    INCF    RESULT_L,F      ; Propagate carry to high byte
    MOVF    DIV_COUNT,W
    ADDWF   RESULT_L,F      ; Add high bytes
    
    ; Step 3: Calculate (ADC * 4) and add to result
    MOVF    TEMP_VAL,W
    MOVWF   RESULT_H
    BCF     STATUS,0        ; Clear carry
    RLF     RESULT_H,F      ; Shift left twice to multiply by 4
    RLF     RESULT_H,F
    
    ; Add (ADC * 4) to accumulated result
    MOVF    RESULT_H,W
    ADDWF   MULT_A,F        ; Add to low byte
    BTFSC   STATUS,0        ; Check for carry
    INCF    RESULT_L,F      ; Propagate carry
    
    ; Final result: RESULT_L contains high byte = percentage (0-100)
    MOVF    RESULT_L,W
    MOVWF   TARGET_POS
    
    ; Force to 100% if POT_ADC >= 254 (handles rounding)
    MOVLW   254
    SUBWF   POT_ADC,W
    BTFSC   STATUS,0        ; C=1 if POT_ADC >= 254
    GOTO    FORCE_100
    
    ; Limit maximum value to 100
    MOVF    TARGET_POS,W
    SUBLW   100             ; W = 100 - TARGET_POS
    BTFSS   STATUS,0        ; C=0 if TARGET_POS > 100
    GOTO    LIMIT_100
    RETURN
    
FORCE_100:
    MOVLW   100
    MOVWF   TARGET_POS
    RETURN
    
LIMIT_100:
    MOVLW   100
    MOVWF   TARGET_POS
    RETURN

;-----------------------------------------------------------------------------
; SHOW_LABELS - Display static text on LCD
; Initializes LCD with fixed labels and zero values
;-----------------------------------------------------------------------------
SHOW_LABELS:
    ; Line 1: "Cur:%000.0" - Current curtain position
    MOVLW   LCD_LINE1
    CALL    LCD_CMD

    MOVLW   'C'
    CALL    LCD_CHR
    MOVLW   'u'
    CALL    LCD_CHR
    MOVLW   'r'
    CALL    LCD_CHR
    MOVLW   ':'
    CALL    LCD_CHR
    MOVLW   '%'
    CALL    LCD_CHR
    MOVLW   '0'             ; Initial display: 000.0
    CALL    LCD_CHR
    MOVLW   '0'
    CALL    LCD_CHR
    MOVLW   '0'
    CALL    LCD_CHR
    MOVLW   '.'
    CALL    LCD_CHR
    MOVLW   '0'
    CALL    LCD_CHR

    
    ; Line 2: "LDR:000.0" - Light sensor value
    MOVLW   LCD_LINE2
    CALL    LCD_CMD
    
    MOVLW   'L'
    CALL    LCD_CHR
    MOVLW   'D'
    CALL    LCD_CHR
    MOVLW   'R'
    CALL    LCD_CHR
    MOVLW   ':'
    CALL    LCD_CHR
    MOVLW   '0'             ; Initial display: 000.0
    CALL    LCD_CHR
    MOVLW   '0'
    CALL    LCD_CHR
    MOVLW   '0'
    CALL    LCD_CHR
    
    RETURN

;-----------------------------------------------------------------------------
; DISPLAY_NUMBER - Display 3-digit decimal number (0-255)
; Input: W register contains number to display
; Output: Displays as "XXX" on LCD
;-----------------------------------------------------------------------------
DISPLAY_NUMBER:
    MOVWF   TEMP_VAL        ; Save input value
    ; Initialize all digit counters
    CLRF    DIGIT_100       ; Hundreds digit
    CLRF    DIGIT_10        ; Tens digit
    CLRF    DIGIT_1         ; Ones digit
    
    ; Extract hundreds digit by repeated subtraction
LOOP_100:
    MOVLW   100
    SUBWF   TEMP_VAL,W      ; W = TEMP_VAL - 100
    BTFSS   STATUS,0        ; C=0 if TEMP_VAL < 100
    GOTO    DONE_100
    MOVWF   TEMP_VAL        ; Update TEMP_VAL with remainder
    INCF    DIGIT_100,F     ; Increment hundreds counter
    GOTO    LOOP_100
DONE_100:

    ; Extract tens digit by repeated subtraction
LOOP_10:
    MOVLW   10
    SUBWF   TEMP_VAL,W      ; W = TEMP_VAL - 10
    BTFSS   STATUS,0        ; C=0 if TEMP_VAL < 10
    GOTO    DONE_10
    MOVWF   TEMP_VAL        ; Update TEMP_VAL with remainder
    INCF    DIGIT_10,F      ; Increment tens counter
    GOTO    LOOP_10
DONE_10:

    ; Ones digit is what remains
    MOVF    TEMP_VAL,W
    MOVWF   DIGIT_1
    
    ; Display all three digits as ASCII characters
    MOVF    DIGIT_100,W
    ADDLW   '0'             ; Convert to ASCII
    CALL    LCD_CHR
    
    MOVF    DIGIT_10,W
    ADDLW   '0'             ; Convert to ASCII
    CALL    LCD_CHR
    
    MOVF    DIGIT_1,W
    ADDLW   '0'             ; Convert to ASCII
    CALL    LCD_CHR
    
    RETURN

;-----------------------------------------------------------------------------
; LCD FUNCTIONS
; Standard HD44780-compatible LCD driver routines
;-----------------------------------------------------------------------------
LCD_INIT:
    ; Wait for LCD power-up stabilization
    CALL    DELAY_20MS
    
    ; Function Set: 8-bit mode, 2 lines, 5x7 font
    MOVLW   0x38
    CALL    LCD_CMD
    
    ; Display ON, Cursor OFF, Blink OFF
    MOVLW   0x0C
    CALL    LCD_CMD
    
    ; Entry Mode: Increment cursor, No display shift
    MOVLW   0x06
    CALL    LCD_CMD
    
    ; Clear Display
    MOVLW   0x01
    CALL    LCD_CMD
    CALL    DELAY_20MS      ; Clear command needs extra time
    
    RETURN

LCD_CMD:
    ; Send command byte to LCD
    MOVWF   PORTB           ; Put command on data bus
    BCF     PORTD,LCD_RS    ; RS=0 for command mode
    CALL    LCD_PULSE       ; Generate enable pulse
    RETURN

LCD_CHR:
    ; Send data byte (character) to LCD
    MOVWF   PORTB           ; Put data on data bus
    BSF     PORTD,LCD_RS    ; RS=1 for data mode
    CALL    LCD_PULSE       ; Generate enable pulse
    RETURN

LCD_PULSE:
    ; Generate enable pulse (high-low transition)
    BSF     PORTD,LCD_EN    ; Enable = 1
    CALL    DELAY_500US     ; Hold enable high
    BCF     PORTD,LCD_EN    ; Enable = 0 (latch data)
    CALL    DELAY_500US     ; Wait for LCD to process
    RETURN

;-----------------------------------------------------------------------------
; UART FUNCTIONS (EUSART)
; Asynchronous serial communication at 9600 baud
;-----------------------------------------------------------------------------
UART_INIT:
    ; Configure baud rate for 9600 @ 20MHz
    BANKSEL SPBRG
    MOVLW   25              ; For 20MHz: SPBRG=25 (for 8MHz use 51)
    MOVWF   SPBRG

    ; Configure transmitter
    BANKSEL TXSTA
    MOVLW   0x24            ; BRGH=1 (high speed), SYNC=0 (async), TXEN=1 (TX enable)
    MOVWF   TXSTA

    ; Configure receiver
    BANKSEL RCSTA
    MOVLW   0x90            ; SPEN=1 (serial port enable), CREN=1 (continuous receive)
    MOVWF   RCSTA
    RETURN

UART_TX_BYTE:
    ; Transmit one byte via UART
    ; Input: W register contains byte to send
WAIT_TX:
    BANKSEL PIR1
    BTFSS   PIR1,4          ; Wait for TXIF (transmit buffer empty)
    GOTO    WAIT_TX
    BANKSEL TXREG
    MOVWF   TXREG           ; Write byte to transmit register
    RETURN

UART_RX_BYTE:
    ; Receive one byte via UART
    ; Output: W register contains received byte
WAIT_RX:
    BANKSEL PIR1
    BTFSS   PIR1,5          ; Wait for RCIF (receive buffer full)
    GOTO    WAIT_RX

    ; Check for framing error
    BANKSEL RCSTA
    BTFSC   RCSTA,2         ; FERR bit
    GOTO    DISCARD_FERR

    ; Check for overrun error
    BTFSC   RCSTA,1         ; OERR bit
    GOTO    FIX_OERR

    ; No errors, read data
    BANKSEL RCREG
    MOVF    RCREG,W         ; Read received byte
    RETURN

DISCARD_FERR:
    ; Handle framing error by discarding byte
    BANKSEL RCREG
    MOVF    RCREG,W         ; Read to clear RCIF, discard data
    RETURN

FIX_OERR:
    ; Clear overrun error by toggling CREN
    BCF     RCSTA,4         ; CREN=0 (disable receiver)
    BSF     RCSTA,4         ; CREN=1 (re-enable receiver)
    GOTO    WAIT_RX         ; Try receiving again


;-----------------------------------------------------------------------------
; UART_SERVICE - Communication protocol handler (Curtain + Light)
; GET Commands (read values):
;   0x01 - Get curtain fractional part (CURT_L)
;   0x02 - Get curtain integral part (CURT_H)
;   0x07 - Get light fractional part (LIGHT_L)
;   0x08 - Get light integral part (LIGHT_H)
; SET Commands (write values):
;   10xxxxxxB (0x80-0xBF) - Set curtain fractional (lower 6 bits = 0-63)
;   11xxxxxxB (0xC0-0xFF) - Set curtain integral (lower 6 bits = 0-63)
;-----------------------------------------------------------------------------
UART_SERVICE:
    ; Check if data available (RCIF flag)
    BANKSEL PIR1
    BTFSS   PIR1,5          ; RCIF bit
    RETURN                  ; No data, exit

    ; Receive one command byte
    CALL    UART_RX_BYTE
    BANKSEL UART_RX
    MOVWF   UART_RX         ; Store received command

    ; ---------- Process GET commands ----------
    ; Check for 0x01: Get CURT_L
    BANKSEL UART_RX
    MOVF    UART_RX,W
    XORLW   0x01
    BTFSC   STATUS,2        ; Z=1 if command == 0x01
    GOTO    SEND_CURT_L

    ; Check for 0x02: Get CURT_H
    BANKSEL UART_RX
    MOVF    UART_RX,W
    XORLW   0x02
    BTFSC   STATUS,2        ; Z=1 if command == 0x02
    GOTO    SEND_CURT_H

    ; Check for 0x07: Get LIGHT_L
    BANKSEL UART_RX
    MOVF    UART_RX,W
    XORLW   0x07
    BTFSC   STATUS,2        ; Z=1 if command == 0x07
    GOTO    SEND_LIGHT_L

    ; Check for 0x08: Get LIGHT_H
    BANKSEL UART_RX
    MOVF    UART_RX,W
    XORLW   0x08
    BTFSC   STATUS,2        ; Z=1 if command == 0x08
    GOTO    SEND_LIGHT_H

    ; ---------- Process SET commands ----------
    ; Check for 10xxxxxx pattern: Set CURT_L
    BANKSEL UART_RX
    MOVF    UART_RX,W
    ANDLW   0xC0            ; Mask upper 2 bits
    XORLW   0x80            ; Compare with 10xxxxxx
    BTFSC   STATUS,2        ; Z=1 if pattern matches
    GOTO    SET_CURT_L

    ; Check for 11xxxxxx pattern: Set CURT_H
    BANKSEL UART_RX
    MOVF    UART_RX,W
    ANDLW   0xC0            ; Mask upper 2 bits
    XORLW   0xC0            ; Compare with 11xxxxxx
    BTFSC   STATUS,2        ; Z=1 if pattern matches
    GOTO    SET_CURT_H

    ; Unknown command, ignore
    RETURN

; GET command handlers - Send current values
SEND_CURT_L:
    BANKSEL CURT_L
    MOVF    CURT_L,W
    CALL    UART_TX_BYTE
    RETURN

SEND_CURT_H:
    BANKSEL CURT_H
    MOVF    CURT_H,W
    CALL    UART_TX_BYTE
    RETURN

SEND_LIGHT_L:
    BANKSEL LIGHT_L
    MOVF    LIGHT_L,W
    CALL    UART_TX_BYTE
    RETURN


SEND_LIGHT_H:
    ; Send raw LDR_ADC value (0-255)
    BANKSEL LDR_ADC
    MOVF    LDR_ADC,W
    CALL    UART_TX_BYTE
    RETURN

; SET command handlers - Store received values
SET_CURT_L:
    ; Extract fractional value from lower 6 bits
    BANKSEL UART_RX
    MOVF    UART_RX,W
    ANDLW   0x3F            ; Mask lower 6 bits (0-63)
    
    ; Save to both CURT_L and SAVED_CURT_L
    BANKSEL CURT_L
    MOVWF   CURT_L
    BANKSEL SAVED_CURT_L
    MOVWF   SAVED_CURT_L
    
    ; Set UART override flag
    MOVLW   1
    BANKSEL UART_OVERRIDE
    MOVWF   UART_OVERRIDE
    RETURN

SET_CURT_H:
    ; Extract integral value from lower 6 bits
    BANKSEL UART_RX
    MOVF    UART_RX,W
    ANDLW   0x3F            ; Mask lower 6 bits (0-63)
    
    ; Save to both CURT_H and SAVED_CURT_H
    BANKSEL CURT_H
    MOVWF   CURT_H
    BANKSEL SAVED_CURT_H
    MOVWF   SAVED_CURT_H

    ; Set motor target position to new curtain value
    BANKSEL CURT_H
    MOVF    CURT_H,W
    BANKSEL TARGET_POS
    MOVWF   TARGET_POS
    
    ; Update POT_LAST to prevent pot from overriding UART command
    BANKSEL POT_ADC
    MOVF    POT_ADC,W
    BANKSEL POT_LAST
    MOVWF   POT_LAST

    ; Set UART control active flag
    MOVLW   1
    BANKSEL UART_OVERRIDE
    MOVWF   UART_OVERRIDE
    RETURN





;-----------------------------------------------------------------------------
; DELAY FUNCTIONS
; Timing routines for LCD and ADC operations
;-----------------------------------------------------------------------------
DELAY_20MS:
    ; Delay approximately 20 milliseconds
    MOVLW   40              ; 40 loops * 500us = 20ms
    MOVWF   DELAY_COUNT3
DELAY_20MS_LOOP:
    CALL    DELAY_500US
    DECFSZ  DELAY_COUNT3,F
    GOTO    DELAY_20MS_LOOP
    RETURN

DELAY_5MS:
    ; Delay approximately 5 milliseconds
    MOVLW   10              ; 10 loops * 500us = 5ms
    MOVWF   DELAY_COUNT3
DELAY_5MS_LOOP:
    CALL    DELAY_500US
    DECFSZ  DELAY_COUNT3,F
    GOTO    DELAY_5MS_LOOP
    RETURN

DELAY_500US:
    ; Delay approximately 500 microseconds
    MOVLW   250             ; Loop count for ~500us @ 20MHz
    MOVWF   DELAY_COUNT2
DELAY_500US_LOOP:
    NOP                     ; Small delay in loop
    DECFSZ  DELAY_COUNT2,F
    GOTO    DELAY_500US_LOOP
    RETURN

    END
