library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity microcontroller is
	 generic(
        Clk_divider : integer := 8000  
	 );
    Port (
        clk_in     : in  STD_LOGIC;
        rst        : in  STD_LOGIC;
		  btn_in     : in  STD_LOGIC_VECTOR (3 downto 0);
        led_out    : out STD_LOGIC_VECTOR (3 downto 0);
        buzzer_out : out STD_LOGIC;
        seg        : out STD_LOGIC_VECTOR (7 downto 0);
        dig        : out STD_LOGIC_VECTOR (3 downto 0);
        halt_out   : out STD_LOGIC
    );
end microcontroller;

architecture Behavioral of microcontroller is

	 -- Clock divider
	 signal clk			: std_logic := '0';
	 signal counter	: integer range 0 to Clk_divider := 0;

    -- Instructions
    constant LDA  : std_logic_vector(3 downto 0) := "0000"; -- A <= RAM[ADDR]
	 constant LDB  : std_logic_vector(3 downto 0) := "0001"; -- B <= RAM[ADDR]
    constant LDIA : std_logic_vector(3 downto 0) := "0010";	-- A <= OPERAND
	 constant LDIB : std_logic_vector(3 downto 0) := "0011";	-- B <= OPERAND
    constant ADD  : std_logic_vector(3 downto 0) := "0100";	-- RAM[ADDR] <= A + B
    constant SUB  : std_logic_vector(3 downto 0) := "0101"; -- RAM[ADDR] <= A - B
	 constant SAND : std_logic_vector(3 downto 0) := "0110"; -- RAM[ADDR] <= A AND B
    constant JMP  : std_logic_vector(3 downto 0) := "0111"; -- PC <= ADDRESSBUS[RAM]
	 constant JMPZ : std_logic_vector(3 downto 0) := "1000"; -- PC <= ADDRESSBUS[RAM] IF ZERO_F
    constant CONP : std_logic_vector(3 downto 0) := "1001"; -- SET IN/OUT FOR GPIO
	 constant REP	: std_logic_vector(3 downto 0) := "1010"; -- READ GPIO (ALL PINS)
	 constant STP	: std_logic_vector(3 downto 0) := "1011"; -- SET GPIO (OUTPUT PINS ONLY)
    constant HLT  : std_logic_vector(3 downto 0) := "1100"; -- SELF EXPLANATORY LOL
    constant TONE : std_logic_vector(3 downto 0) := "1101"; -- SET BUZZER NOTE (OPERAND)
    constant DISP : std_logic_vector(3 downto 0) := "1110"; -- SET 7-SEG DISPLAY (RAM[ADDR])


    -- Control signals
    signal PC_OUT, PC_CE, JMP_sig : std_logic;
    signal AR_IN                  : std_logic;
    signal RAM_IN, RAM_OUT        : std_logic;
    signal IR_IN                  : std_logic;
    signal OP_IN, OP_OUT          : std_logic;
    signal A_IN            		 : std_logic;
    signal B_IN                   : std_logic;
    signal ALU_OUT					 : std_logic;
	 signal AND_sig, SUB_sig       : std_logic;
    signal GPIO_CONF_IN           : std_logic;
	 signal GPIO_OUT_IN 				 : std_logic;
	 signal GPIO_READ					 : std_logic;
	 signal BUZZ_IN                : std_logic;
	 signal DISP_IN                : std_logic;
	 signal ZERO_F						 : std_logic;
    signal HLT_sig                : std_logic;

    -- Busses and regs
    signal Databus     : std_logic_vector(7 downto 0);
	 signal Addressbus  : std_logic_vector(12 downto 0);
    signal RAM_data    : std_logic_vector(16 downto 0); --opcode[0-3], operand[4-13]
    signal PC          : std_logic_vector(12 downto 0);
    signal AR          : std_logic_vector(12 downto 0);
    signal IR          : std_logic_vector(3 downto 0);
    signal OP          : std_logic_vector(7 downto 0);
    signal A_reg       : std_logic_vector(7 downto 0);
    signal B_reg       : std_logic_vector(7 downto 0);
    signal ALU_res     : std_logic_vector(7 downto 0);
	 signal GPIO_conf_reg	  : std_logic_vector(3 downto 0);
	 signal GPIO_out_reg	  : std_logic_vector(3 downto 0);
	 signal BUZZ_reg       : std_logic_vector(7 downto 0) := (others => '0');
	 signal DISP_reg       : std_logic_vector(7 downto 0) := (others => '0');

    -- Hardware passive buzzer tone generator (driven by 50 MHz clk_in)
    signal tone_half_period : integer range 0 to 200000 := 0;
    signal tone_cnt         : integer range 0 to 200000 := 0;
    signal buzzer_sig       : std_logic := '0';

    -- Hardware 4-digit 7-segment display multiplexer (active-low seg & dig)
    signal seg_refresh_cnt : unsigned(15 downto 0) := (others => '0');
    signal seg_d0, seg_d1, seg_d2, seg_d3 : std_logic_vector(7 downto 0) := (others => '1');

    -- 7-segment active-low pattern (DP,G,F,E,D,C,B,A)
    function seg_encode(code : integer range 0 to 17) return std_logic_vector is
    begin
        case code is
            when 0  => return "11000000"; -- '0'
            when 1  => return "11111001"; -- '1'
            when 2  => return "10100100"; -- '2'
            when 3  => return "10110000"; -- '3'
            when 4  => return "10011001"; -- '4'
            when 5  => return "10010010"; -- '5'
            when 6  => return "10000010"; -- '6'
            when 7  => return "11111000"; -- '7'
            when 8  => return "10000000"; -- '8'
            when 9  => return "10010000"; -- '9'
            when 10 => return "10010010"; -- 'S'
            when 11 => return "10111111"; -- '-'
            when 12 => return "11000111"; -- 'L'
            when 13 => return "11000000"; -- 'O'
            when 14 => return "10000110"; -- 'E'
            when 15 => return "10001100"; -- 'P'
            when 16 => return "10001000"; -- 'A'
            when others => return "11111111"; -- blank
        end case;
    end function;
    
    signal step : std_logic_vector(2 downto 0) := "000";

    type ram_type is array (0 to 8191) of std_logic_vector(16 downto 0);
signal RAM : ram_type := (
	   0 => "00000000011111001", --   0: CONP 15 -- led_out(3..0) = all outputs
      1 => "00001101001001011", --   1: STP CONST_LED_OFF(420) -- All 4 LEDs OFF (active-low 1111)
      2 => "00000000000001101", --   2: TONE 0 -- Silence buzzer
      3 => "00000000100010010", --   3: LDIA 17 -- Initial LFSR/LCG seed
      4 => "00000000000000011", --   4: LDIB 0
      5 => "00001101011000100", --   5: ADD VAR_RAND(428)
      6 => "00000000000000010", --   6: LDIA 0
      7 => "00000000000000011", --   7: LDIB 0
      8 => "00001101011010100", --   8: ADD VAR_LEVEL(429)
      9 => "00001101011011110", --   9: DISP VAR_LEVEL(429) -- Show S-00 on 7-seg (IDLE)
     10 => "00001101011000000", --  10: LDA VAR_RAND(428)
     11 => "00000001101010011", --  11: LDIB 53
     12 => "00001101011000100", --  12: ADD VAR_RAND(428) -- Mix pseudo-random counter
     13 => "00001101100011010", --  13: REP VAR_BTN_RAW(433)
     14 => "00001101100010000", --  14: LDA VAR_BTN_RAW(433)
     15 => "00000000011110011", --  15: LDIB 15
     16 => "00001101100100101", --  16: SUB VAR_TMP(434) -- ZERO_F=1 if no button pressed (1111)
     17 => "00000000010101000", --  17: JMPZ IDLE_LOOP(10)
     18 => "00001101001001011", --  18: STP CONST_LED_OFF(420)
     19 => "00001101011000000", --  19: LDA VAR_RAND(428)
     20 => "00000001001010011", --  20: LDIB 37
     21 => "00001101011000100", --  21: ADD VAR_RAND(428)
     22 => "00001101100011010", --  22: REP VAR_BTN_RAW(433)
     23 => "00001101100010000", --  23: LDA VAR_BTN_RAW(433)
     24 => "00000000011110011", --  24: LDIB 15
     25 => "00001101100100101", --  25: SUB VAR_TMP(434)
     26 => "00000000111001000", --  26: JMPZ NEW_GAME(28)
     27 => "00000000100110111", --  27: JMP IDLE_WAIT_REL(19)
     28 => "00000000000010010", --  28: LDIA 1
     29 => "00000000000000011", --  29: LDIB 0
     30 => "00001101011010100", --  30: ADD VAR_LEVEL(429)
     31 => "00001101011011110", --  31: DISP VAR_LEVEL(429) -- Show S-01 on 7-seg
     32 => "00001101011000000", --  32: LDA VAR_RAND(428)
     33 => "00000000000110011", --  33: LDIB 3
     34 => "00000110111000110", --  34: SAND SEQ_MEM(220) -- Store random step 0 (0..3)
     35 => "00000000000000010", --  35: LDIA 0
     36 => "00000000000000011", --  36: LDIB 0
     37 => "00001101011100100", --  37: ADD VAR_SEQ_IDX(430)
     38 => "00000110111000010", --  38: LDIA SEQ_MEM(220)
     39 => "00001101011100001", --  39: LDB VAR_SEQ_IDX(430)
     40 => "00000001010010100", --  40: ADD SEQ_READ_INS(41)
     41 => "00000110111000000", --  41: LDA SEQ_MEM(220) -- A <= sequence_mem[VAR_SEQ_IDX]
     42 => "00000000000000011", --  42: LDIB 0
     43 => "00001101100100101", --  43: SUB VAR_TMP(434) -- ZERO_F=1 if step == 0
     44 => "00000001111011000", --  44: JMPZ SHOW_STEP_0(61)
     45 => "00000000000010011", --  45: LDIB 1
     46 => "00001101100100101", --  46: SUB VAR_TMP(434) -- ZERO_F=1 if step == 1
     47 => "00000010001111000", --  47: JMPZ SHOW_STEP_1(71)
     48 => "00000000000100011", --  48: LDIB 2
     49 => "00001101100100101", --  49: SUB VAR_TMP(434) -- ZERO_F=1 if step == 2
     50 => "00000010100011000", --  50: JMPZ SHOW_STEP_2(81)
     51 => "00001101010011011", --  51: STP CONST_LED_3(425) -- Show LED3 500ms
     52 => "00000000010111101", --  52: TONE 11 -- Tone E5
     53 => "00000001101000010", --  53: LDIA 52 -- wait = 52
     54 => "00000000000000011", --  54: LDIB 0
     55 => "00001101100110100", --  55: ADD VAR_WAIT_CNT(435)
     56 => "00000001111000010", --  56: LDIA _ret_w_1(60) -- return -> _ret_w_1
     57 => "00000000000000011", --  57: LDIB 0
     58 => "00001011101010100", --  58: ADD SIMPLE_WAIT_RET(373)
     59 => "00001011100000111", --  59: JMP SIMPLE_WAIT_LOOP(368)
     60 => "00000010110100111", --  60: JMP SHOW_STEP_GAP(90)
     61 => "00001101001101011", --  61: STP CONST_LED_0(422) -- Show LED0 500ms
     62 => "00000000000111101", --  62: TONE 3 -- Tone E4
     63 => "00000001101000010", --  63: LDIA 52 -- wait = 52
     64 => "00000000000000011", --  64: LDIB 0
     65 => "00001101100110100", --  65: ADD VAR_WAIT_CNT(435)
     66 => "00000010001100010", --  66: LDIA _ret_w_2(70) -- return -> _ret_w_2
     67 => "00000000000000011", --  67: LDIB 0
     68 => "00001011101010100", --  68: ADD SIMPLE_WAIT_RET(373)
     69 => "00001011100000111", --  69: JMP SIMPLE_WAIT_LOOP(368)
     70 => "00000010110100111", --  70: JMP SHOW_STEP_GAP(90)
     71 => "00001101001111011", --  71: STP CONST_LED_1(423) -- Show LED1 500ms
     72 => "00000000001111101", --  72: TONE 7 -- Tone A4
     73 => "00000001101000010", --  73: LDIA 52 -- wait = 52
     74 => "00000000000000011", --  74: LDIB 0
     75 => "00001101100110100", --  75: ADD VAR_WAIT_CNT(435)
     76 => "00000010100000010", --  76: LDIA _ret_w_3(80) -- return -> _ret_w_3
     77 => "00000000000000011", --  77: LDIB 0
     78 => "00001011101010100", --  78: ADD SIMPLE_WAIT_RET(373)
     79 => "00001011100000111", --  79: JMP SIMPLE_WAIT_LOOP(368)
     80 => "00000010110100111", --  80: JMP SHOW_STEP_GAP(90)
     81 => "00001101010001011", --  81: STP CONST_LED_2(424) -- Show LED2 500ms
     82 => "00000000010101101", --  82: TONE 10 -- Tone D5
     83 => "00000001101000010", --  83: LDIA 52 -- wait = 52
     84 => "00000000000000011", --  84: LDIB 0
     85 => "00001101100110100", --  85: ADD VAR_WAIT_CNT(435)
     86 => "00000010110100010", --  86: LDIA _ret_w_4(90) -- return -> _ret_w_4
     87 => "00000000000000011", --  87: LDIB 0
     88 => "00001011101010100", --  88: ADD SIMPLE_WAIT_RET(373)
     89 => "00001011100000111", --  89: JMP SIMPLE_WAIT_LOOP(368)
     90 => "00001101001001011", --  90: STP CONST_LED_OFF(420) -- 250ms OFF gap
     91 => "00000000000001101", --  91: TONE 0 -- Tone REST
     92 => "00000000110100010", --  92: LDIA 26 -- wait = 26
     93 => "00000000000000011", --  93: LDIB 0
     94 => "00001101100110100", --  94: ADD VAR_WAIT_CNT(435)
     95 => "00000011000110010", --  95: LDIA _ret_w_5(99) -- return -> _ret_w_5
     96 => "00000000000000011", --  96: LDIB 0
     97 => "00001011101010100", --  97: ADD SIMPLE_WAIT_RET(373)
     98 => "00001011100000111", --  98: JMP SIMPLE_WAIT_LOOP(368)
     99 => "00001101011100000", --  99: LDA VAR_SEQ_IDX(430)
    100 => "00000000000010011", -- 100: LDIB 1
    101 => "00001101011100100", -- 101: ADD VAR_SEQ_IDX(430)
    102 => "00001101011100000", -- 102: LDA VAR_SEQ_IDX(430)
    103 => "00001101011010001", -- 103: LDB VAR_LEVEL(429)
    104 => "00001101100100101", -- 104: SUB VAR_TMP(434)
    105 => "00001000000001000", -- 105: JMPZ WAIT_INPUT_INIT(256)
    106 => "00000001001100111", -- 106: JMP SHOW_SEQ_STEP(38)
    107 => "00001101001001011", -- 107: STP CONST_LED_OFF(420) -- 600ms inter-round pause
    108 => "00000000000001101", -- 108: TONE 0 -- Tone REST
    109 => "00000001111100010", -- 109: LDIA 62 -- wait = 62
    110 => "00000000000000011", -- 110: LDIB 0
    111 => "00001101100110100", -- 111: ADD VAR_WAIT_CNT(435)
    112 => "00000011101000010", -- 112: LDIA _ret_w_6(116) -- return -> _ret_w_6
    113 => "00000000000000011", -- 113: LDIB 0
    114 => "00001011101010100", -- 114: ADD SIMPLE_WAIT_RET(373)
    115 => "00001011100000111", -- 115: JMP SIMPLE_WAIT_LOOP(368)
    116 => "00000001000110111", -- 116: JMP SHOW_SEQ_INIT(35)
    117 => "00001101010101110", -- 117: DISP CONST_DISP_WIN(426) -- Show PASS on 7-seg
    118 => "00001101001011011", -- 118: STP CONST_LED_ALL(421) -- Win C5
    119 => "00000000010011101", -- 119: TONE 9 -- Tone C5
    120 => "00000000011100010", -- 120: LDIA 14 -- wait = 14
    121 => "00000000000000011", -- 121: LDIB 0
    122 => "00001101100110100", -- 122: ADD VAR_WAIT_CNT(435)
    123 => "00000011111110010", -- 123: LDIA _ret_w_7(127) -- return -> _ret_w_7
    124 => "00000000000000011", -- 124: LDIB 0
    125 => "00001011101010100", -- 125: ADD SIMPLE_WAIT_RET(373)
    126 => "00001011100000111", -- 126: JMP SIMPLE_WAIT_LOOP(368)
    127 => "00001101001001011", -- 127: STP CONST_LED_OFF(420) -- Win E5
    128 => "00000000010111101", -- 128: TONE 11 -- Tone E5
    129 => "00000000011100010", -- 129: LDIA 14 -- wait = 14
    130 => "00000000000000011", -- 130: LDIB 0
    131 => "00001101100110100", -- 131: ADD VAR_WAIT_CNT(435)
    132 => "00000100010000010", -- 132: LDIA _ret_w_8(136) -- return -> _ret_w_8
    133 => "00000000000000011", -- 133: LDIB 0
    134 => "00001011101010100", -- 134: ADD SIMPLE_WAIT_RET(373)
    135 => "00001011100000111", -- 135: JMP SIMPLE_WAIT_LOOP(368)
    136 => "00001101001011011", -- 136: STP CONST_LED_ALL(421) -- Win G5
    137 => "00000000011011101", -- 137: TONE 13 -- Tone G5
    138 => "00000000011100010", -- 138: LDIA 14 -- wait = 14
    139 => "00000000000000011", -- 139: LDIB 0
    140 => "00001101100110100", -- 140: ADD VAR_WAIT_CNT(435)
    141 => "00000100100010010", -- 141: LDIA _ret_w_9(145) -- return -> _ret_w_9
    142 => "00000000000000011", -- 142: LDIB 0
    143 => "00001011101010100", -- 143: ADD SIMPLE_WAIT_RET(373)
    144 => "00001011100000111", -- 144: JMP SIMPLE_WAIT_LOOP(368)
    145 => "00001101001011011", -- 145: STP CONST_LED_ALL(421) -- Win C6
    146 => "00000000100001101", -- 146: TONE 16 -- Tone C6
    147 => "00000001010000010", -- 147: LDIA 40 -- wait = 40
    148 => "00000000000000011", -- 148: LDIB 0
    149 => "00001101100110100", -- 149: ADD VAR_WAIT_CNT(435)
    150 => "00000100110100010", -- 150: LDIA _ret_w_10(154) -- return -> _ret_w_10
    151 => "00000000000000011", -- 151: LDIB 0
    152 => "00001011101010100", -- 152: ADD SIMPLE_WAIT_RET(373)
    153 => "00001011100000111", -- 153: JMP SIMPLE_WAIT_LOOP(368)
    154 => "00000000000001101", -- 154: TONE 0
    155 => "00001010100100111", -- 155: JMP WIN_BLINK_LOOP(338)
    156 => "00001101010111110", -- 156: DISP CONST_DISP_LOSE(427) -- Show LOSE on 7-seg
    157 => "00001101001011011", -- 157: STP CONST_LED_ALL(421) -- Flash 1 ON
    158 => "00000000100101101", -- 158: TONE 18 -- Tone ALARM
    159 => "00000000110100010", -- 159: LDIA 26 -- wait = 26
    160 => "00000000000000011", -- 160: LDIB 0
    161 => "00001101100110100", -- 161: ADD VAR_WAIT_CNT(435)
    162 => "00000101001100010", -- 162: LDIA _ret_w_11(166) -- return -> _ret_w_11
    163 => "00000000000000011", -- 163: LDIB 0
    164 => "00001011101010100", -- 164: ADD SIMPLE_WAIT_RET(373)
    165 => "00001011100000111", -- 165: JMP SIMPLE_WAIT_LOOP(368)
    166 => "00001101001001011", -- 166: STP CONST_LED_OFF(420) -- Flash 1 OFF
    167 => "00000000100011101", -- 167: TONE 17 -- Tone BUZZ
    168 => "00000000110100010", -- 168: LDIA 26 -- wait = 26
    169 => "00000000000000011", -- 169: LDIB 0
    170 => "00001101100110100", -- 170: ADD VAR_WAIT_CNT(435)
    171 => "00000101011110010", -- 171: LDIA _ret_w_12(175) -- return -> _ret_w_12
    172 => "00000000000000011", -- 172: LDIB 0
    173 => "00001011101010100", -- 173: ADD SIMPLE_WAIT_RET(373)
    174 => "00001011100000111", -- 174: JMP SIMPLE_WAIT_LOOP(368)
    175 => "00001101001011011", -- 175: STP CONST_LED_ALL(421) -- Flash 2 ON
    176 => "00000000100101101", -- 176: TONE 18 -- Tone ALARM
    177 => "00000000110100010", -- 177: LDIA 26 -- wait = 26
    178 => "00000000000000011", -- 178: LDIB 0
    179 => "00001101100110100", -- 179: ADD VAR_WAIT_CNT(435)
    180 => "00000101110000010", -- 180: LDIA _ret_w_13(184) -- return -> _ret_w_13
    181 => "00000000000000011", -- 181: LDIB 0
    182 => "00001011101010100", -- 182: ADD SIMPLE_WAIT_RET(373)
    183 => "00001011100000111", -- 183: JMP SIMPLE_WAIT_LOOP(368)
    184 => "00001101001001011", -- 184: STP CONST_LED_OFF(420) -- Flash 2 OFF
    185 => "00000000100011101", -- 185: TONE 17 -- Tone BUZZ
    186 => "00000000110100010", -- 186: LDIA 26 -- wait = 26
    187 => "00000000000000011", -- 187: LDIB 0
    188 => "00001101100110100", -- 188: ADD VAR_WAIT_CNT(435)
    189 => "00000110000010010", -- 189: LDIA _ret_w_14(193) -- return -> _ret_w_14
    190 => "00000000000000011", -- 190: LDIB 0
    191 => "00001011101010100", -- 191: ADD SIMPLE_WAIT_RET(373)
    192 => "00001011100000111", -- 192: JMP SIMPLE_WAIT_LOOP(368)
    193 => "00001101001011011", -- 193: STP CONST_LED_ALL(421) -- Flash 3 ON
    194 => "00000000001101101", -- 194: TONE 6 -- Tone G4
    195 => "00000000110100010", -- 195: LDIA 26 -- wait = 26
    196 => "00000000000000011", -- 196: LDIB 0
    197 => "00001101100110100", -- 197: ADD VAR_WAIT_CNT(435)
    198 => "00000110010100010", -- 198: LDIA _ret_w_15(202) -- return -> _ret_w_15
    199 => "00000000000000011", -- 199: LDIB 0
    200 => "00001011101010100", -- 200: ADD SIMPLE_WAIT_RET(373)
    201 => "00001011100000111", -- 201: JMP SIMPLE_WAIT_LOOP(368)
    202 => "00001101001001011", -- 202: STP CONST_LED_OFF(420) -- Flash 3 OFF
    203 => "00000000000111101", -- 203: TONE 3 -- Tone E4
    204 => "00000000110100010", -- 204: LDIA 26 -- wait = 26
    205 => "00000000000000011", -- 205: LDIB 0
    206 => "00001101100110100", -- 206: ADD VAR_WAIT_CNT(435)
    207 => "00000110100110010", -- 207: LDIA _ret_w_16(211) -- return -> _ret_w_16
    208 => "00000000000000011", -- 208: LDIB 0
    209 => "00001011101010100", -- 209: ADD SIMPLE_WAIT_RET(373)
    210 => "00001011100000111", -- 210: JMP SIMPLE_WAIT_LOOP(368)
    211 => "00000000000001101", -- 211: TONE 0
    212 => "00000000010100111", -- 212: JMP IDLE_LOOP(10)
    220 => "00000000000000000", -- 220: SEQ_MEM[0] = 0
    221 => "00000000000000000", -- 221: SEQ_MEM[1] = 0
    222 => "00000000000000000", -- 222: SEQ_MEM[2] = 0
    223 => "00000000000000000", -- 223: SEQ_MEM[3] = 0
    224 => "00000000000000000", -- 224: SEQ_MEM[4] = 0
    225 => "00000000000000000", -- 225: SEQ_MEM[5] = 0
    226 => "00000000000000000", -- 226: SEQ_MEM[6] = 0
    227 => "00000000000000000", -- 227: SEQ_MEM[7] = 0
    228 => "00000000000000000", -- 228: SEQ_MEM[8] = 0
    229 => "00000000000000000", -- 229: SEQ_MEM[9] = 0
    230 => "00000000000000000", -- 230: SEQ_MEM[10] = 0
    231 => "00000000000000000", -- 231: SEQ_MEM[11] = 0
    232 => "00000000000000000", -- 232: SEQ_MEM[12] = 0
    233 => "00000000000000000", -- 233: SEQ_MEM[13] = 0
    234 => "00000000000000000", -- 234: SEQ_MEM[14] = 0
    235 => "00000000000000000", -- 235: SEQ_MEM[15] = 0
    256 => "00000000000000010", -- 256: LDIA 0
    257 => "00000000000000011", -- 257: LDIB 0
    258 => "00001101011110100", -- 258: ADD VAR_INPUT_IDX(431)
    259 => "00001101011000000", -- 259: LDA VAR_RAND(428)
    260 => "00000001001010011", -- 260: LDIB 37
    261 => "00001101011000100", -- 261: ADD VAR_RAND(428) -- Mix LFSR-like counter while waiting
    262 => "00001101100011010", -- 262: REP VAR_BTN_RAW(433)
    263 => "00001101100010000", -- 263: LDA VAR_BTN_RAW(433)
    264 => "00000000011110011", -- 264: LDIB 15
    265 => "00001101100100101", -- 265: SUB VAR_TMP(434) -- ZERO_F=1 if all released (1111)
    266 => "00001000000111000", -- 266: JMPZ WAIT_INPUT_LOOP(259)
    267 => "00001101100010000", -- 267: LDA VAR_BTN_RAW(433)
    268 => "00000000000010011", -- 268: LDIB 1
    269 => "00001101100100110", -- 269: SAND VAR_TMP(434)
    270 => "00001000110111000", -- 270: JMPZ IN_BTN_0(283)
    271 => "00001101100010000", -- 271: LDA VAR_BTN_RAW(433)
    272 => "00000000000100011", -- 272: LDIB 2
    273 => "00001101100100110", -- 273: SAND VAR_TMP(434)
    274 => "00001000111111000", -- 274: JMPZ IN_BTN_1(287)
    275 => "00001101100010000", -- 275: LDA VAR_BTN_RAW(433)
    276 => "00000000001000011", -- 276: LDIB 4
    277 => "00001101100100110", -- 277: SAND VAR_TMP(434)
    278 => "00001001000111000", -- 278: JMPZ IN_BTN_2(291)
    279 => "00000000000110010", -- 279: LDIA 3
    280 => "00001101010011011", -- 280: STP CONST_LED_3(425)
    281 => "00000000010111101", -- 281: TONE 11
    282 => "00001001001100111", -- 282: JMP SAVE_PRESSED(294)
    283 => "00000000000000010", -- 283: LDIA 0
    284 => "00001101001101011", -- 284: STP CONST_LED_0(422)
    285 => "00000000000111101", -- 285: TONE 3
    286 => "00001001001100111", -- 286: JMP SAVE_PRESSED(294)
    287 => "00000000000010010", -- 287: LDIA 1
    288 => "00001101001111011", -- 288: STP CONST_LED_1(423)
    289 => "00000000001111101", -- 289: TONE 7
    290 => "00001001001100111", -- 290: JMP SAVE_PRESSED(294)
    291 => "00000000000100010", -- 291: LDIA 2
    292 => "00001101010001011", -- 292: STP CONST_LED_2(424)
    293 => "00000000010101101", -- 293: TONE 10
    294 => "00000000000000011", -- 294: LDIB 0
    295 => "00001101100000100", -- 295: ADD VAR_PRESSED(432)
    296 => "00001101100011010", -- 296: REP VAR_BTN_RAW(433)
    297 => "00001101100010000", -- 297: LDA VAR_BTN_RAW(433)
    298 => "00000000011110011", -- 298: LDIB 15
    299 => "00001101100100101", -- 299: SUB VAR_TMP(434)
    300 => "00001001011101000", -- 300: JMPZ BTN_RELEASED(302)
    301 => "00001001010000111", -- 301: JMP WAIT_BTN_RELEASE(296)
    302 => "00001101001001011", -- 302: STP CONST_LED_OFF(420)
    303 => "00000000000001101", -- 303: TONE 0
    304 => "00000110111000010", -- 304: LDIA SEQ_MEM(220)
    305 => "00001101011110001", -- 305: LDB VAR_INPUT_IDX(431)
    306 => "00001001100110100", -- 306: ADD SEQ_CHK_INS(307)
    307 => "00000110111000000", -- 307: LDA SEQ_MEM(220) -- A <= sequence_mem[VAR_INPUT_IDX]
    308 => "00001101100000001", -- 308: LDB VAR_PRESSED(432)
    309 => "00001101100100101", -- 309: SUB VAR_TMP(434) -- ZERO_F=1 if match
    310 => "00001001110001000", -- 310: JMPZ INPUT_MATCH(312)
    311 => "00000100111000111", -- 311: JMP GAME_OVER(156)
    312 => "00001101011110000", -- 312: LDA VAR_INPUT_IDX(431)
    313 => "00000000000010011", -- 313: LDIB 1
    314 => "00001101011110100", -- 314: ADD VAR_INPUT_IDX(431)
    315 => "00001101011110000", -- 315: LDA VAR_INPUT_IDX(431)
    316 => "00001101011010001", -- 316: LDB VAR_LEVEL(429)
    317 => "00001101100100101", -- 317: SUB VAR_TMP(434) -- ZERO_F=1 if full level matched
    318 => "00001010000001000", -- 318: JMPZ LEVEL_COMPLETE(320)
    319 => "00001000000110111", -- 319: JMP WAIT_INPUT_LOOP(259)
    320 => "00001101011010000", -- 320: LDA VAR_LEVEL(429)
    321 => "00000000100000011", -- 321: LDIB 16
    322 => "00001101100100101", -- 322: SUB VAR_TMP(434)
    323 => "00000011101011000", -- 323: JMPZ WIN_STATE(117)
    324 => "00000110111000010", -- 324: LDIA SEQ_MEM(220)
    325 => "00001101011010001", -- 325: LDB VAR_LEVEL(429)
    326 => "00001010011000100", -- 326: ADD SEQ_WR_INS(332)
    327 => "00001101011000000", -- 327: LDA VAR_RAND(428)
    328 => "00000000000110011", -- 328: LDIB 3
    329 => "00001101100100110", -- 329: SAND VAR_TMP(434)
    330 => "00001101100100000", -- 330: LDA VAR_TMP(434)
    331 => "00000000000000011", -- 331: LDIB 0
    332 => "00000110111000100", -- 332: ADD SEQ_MEM(220) -- sequence_mem[VAR_LEVEL] <= VAR_RAND & 3
    333 => "00001101011010000", -- 333: LDA VAR_LEVEL(429)
    334 => "00000000000010011", -- 334: LDIB 1
    335 => "00001101011010100", -- 335: ADD VAR_LEVEL(429)
    336 => "00001101011011110", -- 336: DISP VAR_LEVEL(429) -- Show updated S-XX on 7-seg
    337 => "00000011010110111", -- 337: JMP ROUND_PAUSE(107)
    338 => "00001101001011011", -- 338: STP CONST_LED_ALL(421)
    339 => "00000000110100010", -- 339: LDIA 26
    340 => "00000000000000011", -- 340: LDIB 0
    341 => "00001101100110100", -- 341: ADD VAR_WAIT_CNT(435)
    342 => "00001101100011010", -- 342: REP VAR_BTN_RAW(433)
    343 => "00001101100010000", -- 343: LDA VAR_BTN_RAW(433)
    344 => "00000000011110011", -- 344: LDIB 15
    345 => "00001101100100101", -- 345: SUB VAR_TMP(434)
    346 => "00001010111001000", -- 346: JMPZ WIN_ON_CONT(348)
    347 => "00000000100100111", -- 347: JMP IDLE_REL_START(18)
    348 => "00001101100110000", -- 348: LDA VAR_WAIT_CNT(435)
    349 => "00000000000010011", -- 349: LDIB 1
    350 => "00001101100110101", -- 350: SUB VAR_WAIT_CNT(435)
    351 => "00001011000011000", -- 351: JMPZ WIN_BLINK_OFF_INIT(353)
    352 => "00001010101100111", -- 352: JMP WIN_BLINK_ON(342)
    353 => "00001101001001011", -- 353: STP CONST_LED_OFF(420)
    354 => "00000000110100010", -- 354: LDIA 26
    355 => "00000000000000011", -- 355: LDIB 0
    356 => "00001101100110100", -- 356: ADD VAR_WAIT_CNT(435)
    357 => "00001101100011010", -- 357: REP VAR_BTN_RAW(433)
    358 => "00001101100010000", -- 358: LDA VAR_BTN_RAW(433)
    359 => "00000000011110011", -- 359: LDIB 15
    360 => "00001101100100101", -- 360: SUB VAR_TMP(434)
    361 => "00001011010111000", -- 361: JMPZ WIN_OFF_CONT(363)
    362 => "00000000100100111", -- 362: JMP IDLE_REL_START(18)
    363 => "00001101100110000", -- 363: LDA VAR_WAIT_CNT(435)
    364 => "00000000000010011", -- 364: LDIB 1
    365 => "00001101100110101", -- 365: SUB VAR_WAIT_CNT(435)
    366 => "00001010100101000", -- 366: JMPZ WIN_BLINK_LOOP(338)
    367 => "00001011001010111", -- 367: JMP WIN_BLINK_OFF(357)
    368 => "00001101100110000", -- 368: LDA VAR_WAIT_CNT(435)
    369 => "00000000000010011", -- 369: LDIB 1
    370 => "00001101100110101", -- 370: SUB VAR_WAIT_CNT(435)
    371 => "00001011101011000", -- 371: JMPZ SIMPLE_WAIT_RET(373)
    372 => "00001011100000111", -- 372: JMP SIMPLE_WAIT_LOOP(368)
    373 => "00000000000000111", -- 373: JMP 0 -- Self-modified return target
    420 => "00000000011110000", -- 420: CONST_LED_OFF = 15 (all LEDs OFF, active-low)
    421 => "00000000000000000", -- 421: CONST_LED_ALL = 0 (all LEDs ON,  active-low)
    422 => "00000000011100000", -- 422: CONST_LED_0 = 14 (LED0 ON, active-low)
    423 => "00000000011010000", -- 423: CONST_LED_1 = 13 (LED1 ON, active-low)
    424 => "00000000010110000", -- 424: CONST_LED_2 = 11 (LED2 ON, active-low)
    425 => "00000000001110000", -- 425: CONST_LED_3 = 7 (LED3 ON, active-low)
    426 => "00000111111100000", -- 426: CONST_DISP_WIN = 254 (display PASS)
    427 => "00000111111110000", -- 427: CONST_DISP_LOSE = 255 (display LOSE)
    428 => "00000000100010000", -- 428: VAR_RAND = 17
    429 => "00000000000010000", -- 429: VAR_LEVEL = 1
    430 => "00000000000000000", -- 430: VAR_SEQ_IDX = 0
    431 => "00000000000000000", -- 431: VAR_INPUT_IDX = 0
    432 => "00000000000000000", -- 432: VAR_PRESSED = 0
    433 => "00000000011110000", -- 433: VAR_BTN_RAW = 15
    434 => "00000000000000000", -- 434: VAR_TMP = 0
    435 => "00000000000000000", -- 435: VAR_WAIT_CNT = 0
    others => "00000000000000000"
);
    attribute ramstyle : string;
    attribute ramstyle of RAM : signal is "M9K";
begin

    -- Bus driving logic
    Databus <= RAM_data(11 downto 4) when RAM_OUT = '1' else
               OP when OP_OUT = '1' else
               ALU_res when ALU_OUT = '1' else
               "0000" & btn_in when GPIO_READ = '1' else
               "ZZZZZZZZ";
	 Addressbus <= PC when PC_OUT = '1' else
						RAM_data(16 downto 4) when RAM_OUT ='1' else
						"ZZZZZZZZZZZZZ";
	 led_out <= GPIO_out_reg;
	 halt_out   <= HLT_sig;
	 buzzer_out <= buzzer_sig;


	 process(BUZZ_reg)
	 begin
	     case BUZZ_reg(4 downto 0) is
	         when "00001" => tone_half_period <= 95556;  -- C4  (261.63 Hz)
	         when "00010" => tone_half_period <= 85131;  -- D4  (293.66 Hz)
	         when "00011" => tone_half_period <= 75843;  -- E4  (329.63 Hz)
	         when "00100" => tone_half_period <= 71587;  -- F4  (349.23 Hz)
	         when "00101" => tone_half_period <= 67568;  -- F#4 (369.99 Hz)
	         when "00110" => tone_half_period <= 63776;  -- G4  (392.00 Hz)
	         when "00111" => tone_half_period <= 56818;  -- A4  (440.00 Hz)
	         when "01000" => tone_half_period <= 50619;  -- B4  (493.88 Hz)
	         when "01001" => tone_half_period <= 47778;  -- C5  (523.25 Hz)
	         when "01010" => tone_half_period <= 42565;  -- D5  (587.33 Hz)
	         when "01011" => tone_half_period <= 37921;  -- E5  (659.25 Hz)
	         when "01100" => tone_half_period <= 35793;  -- F5  (698.46 Hz)
	         when "01101" => tone_half_period <= 31888;  -- G5  (783.99 Hz)
	         when "01110" => tone_half_period <= 28409;  -- A5  (880.00 Hz)
	         when "01111" => tone_half_period <= 25309;  -- B5  (987.77 Hz)
	         when "10000" => tone_half_period <= 23889;  -- C6  (1046.50 Hz)
	         when "10001" => tone_half_period <= 166667; -- Low Buzz  (150 Hz)
	         when "10010" => tone_half_period <= 25000;  -- High Alarm (1000 Hz)
	         when others  => tone_half_period <= 0;      -- Silence / Rest
	     end case;
	 end process;

	 -- Buzzer square-wave generator
	 process(clk_in, rst)
	 begin
	     if rst = '0' then
	         tone_cnt <= 0;
	         buzzer_sig <= '0';
	     elsif rising_edge(clk_in) then
	         if tone_half_period = 0 then
	             tone_cnt <= 0;
	             buzzer_sig <= '0';
	         elsif tone_cnt >= tone_half_period - 1 then
	             tone_cnt <= 0;
	             buzzer_sig <= not buzzer_sig;
	         else
	             tone_cnt <= tone_cnt + 1;
	         end if;
	     end if;
	 end process;

	 -- 7-segment display decoder (DISP_reg: 255=LOSE, 254=PASS, 0..99=S-XX score)
	 process(DISP_reg)
	     variable score_int : integer range 0 to 127;
	     variable d0, d1, d2, d3 : integer range 0 to 17;
	 begin
	     if DISP_reg = x"FF" then
	         d0 := 12; -- 'L'
	         d1 := 13; -- 'O'
	         d2 := 10; -- 'S'
	         d3 := 14; -- 'E'
	     elsif DISP_reg = x"FE" then
	         d0 := 15; -- 'P'
	         d1 := 16; -- 'A'
	         d2 := 10; -- 'S'
	         d3 := 10; -- 'S'
	     else
	         score_int := to_integer(unsigned(DISP_reg(6 downto 0)));
	         d0 := 10; -- 'S'
	         d1 := 11; -- '-'
	         if score_int >= 10 then
	             d2 := (score_int / 10) mod 10;
	             d3 := score_int mod 10;
	         else
	             d2 := 0;
	             d3 := score_int;
	         end if;
	     end if;
	     seg_d0 <= seg_encode(d0);
	     seg_d1 <= seg_encode(d1);
	     seg_d2 <= seg_encode(d2);
	     seg_d3 <= seg_encode(d3);
	 end process;

	 -- 4-digit 7-segment multiplexer (50 MHz clk_in -> ~763 Hz full refresh)
	 process(clk_in, rst)
	 begin
	     if rst = '0' then
	         seg_refresh_cnt <= (others => '0');
	         dig <= "1111";
	         seg <= "11111111";
	     elsif rising_edge(clk_in) then
	         seg_refresh_cnt <= seg_refresh_cnt + 1;
	         case seg_refresh_cnt(15 downto 14) is
	             when "00" =>
	                 dig <= "1110"; -- DIG1 (PIN_133, leftmost)
	                 seg <= seg_d0;
	             when "01" =>
	                 dig <= "1101"; -- DIG2 (PIN_135)
	                 seg <= seg_d1;
	             when "10" =>
	                 dig <= "1011"; -- DIG3 (PIN_136)
	                 seg <= seg_d2;
	             when others =>
	                 dig <= "0111"; -- DIG4 (PIN_137, rightmost)
	                 seg <= seg_d3;
	         end case;
	     end if;
	 end process;
	 -- clock divider
	 process(clk_in, rst)
	 begin
		  if rst = '0' then
				counter <= 0;
				clk <= '0';
	     elsif rising_edge(clk_in) then
				if counter = Clk_divider - 1 then
					clk <= not clk;
					counter <= 0;
				else 
					counter <= counter + 1;
				end if;

		  end if;
	 end process;
	 
    -- ALU 
    process(A_reg, B_reg, SUB_sig, AND_sig)
    begin
			if SUB_sig = '1' then
            ALU_res <= std_logic_vector(unsigned(A_reg) - unsigned(B_reg));
        elsif AND_sig = '1' then
            ALU_res <= A_reg and B_reg;
        else
            ALU_res <= std_logic_vector(unsigned(A_reg) + unsigned(B_reg));
        end if;
    end process;
	 -- Flag reg
	 process(clk, rst)
	 begin
		  if rst = '0' then
            ZERO_F <= '0';
        elsif rising_edge(clk) then
            if ALU_OUT = '1' then
                if ALU_res = "00000000" then
                    ZERO_F <= '1';
                else
                    ZERO_F <= '0';
                end if;
            end if;
        end if;
	 end process;
    -- PC
    process(clk, rst)
    begin
        if rst = '0' then
            PC <= "0000000000000"; -- 13 zeroes, trust me bro
        elsif rising_edge(clk) then
            if JMP_sig = '1' then
                PC <= Addressbus;
            elsif PC_CE = '1' then
                PC <= std_logic_vector(unsigned(PC) + 1);
            end if;
        end if;
    end process;

    -- AR
    process(clk, rst)
    begin
		  if rst = '0' then
            AR <= (others => '0');
        elsif rising_edge(clk) then
            if AR_IN = '1' then
                AR <= Addressbus;
            end if;
        end if;
    end process;

    -- IR
    process(clk, rst)
    begin
	 if rst = '0' then
            IR <= (others => '0');
        elsif rising_edge(clk) then
            if IR_IN = '1' then
                IR <= RAM_data(3 downto 0);
            end if;
        end if;
    end process;

    -- Operand Register
    process(clk, rst)
    begin
		if rst = '0' then
            OP <= (others => '0');
        elsif rising_edge(clk) then
            if OP_IN = '1' then
                OP <= Databus;
            end if;
        end if;
    end process;

    -- A Register
    process(clk, rst)
    begin
	 if rst = '0' then
            A_reg <= (others => '0');
        elsif rising_edge(clk) then
            if A_IN = '1' then
                A_reg <= Databus;
            end if;
        end if;
    end process;

    -- B Register
    process(clk, rst)
    begin
	 if rst = '0' then
            B_reg <= (others => '0');
        elsif rising_edge(clk) then
            if B_IN = '1' then
                B_reg <= Databus;
            end if;
        end if;
    end process;

    -- RAM 
    process(clk)
    begin
        if rising_edge(clk) then
				RAM_data <= RAM(to_integer(unsigned(AR))); 
            if RAM_IN = '1' then
                RAM(to_integer(unsigned(AR))) <= RAM_data(16 downto 12) & Databus & RAM_data(3 downto 0);
            end if;
        end if;
    end process;

    -- GPIO (active-low LEDs default OFF = '1')
    process(clk, rst)
    begin
        if rst = '0' then
            GPIO_out_reg <= "1111";
				GPIO_conf_reg <= "0000";
        elsif rising_edge(clk) then
            if GPIO_CONF_IN = '1' then
                GPIO_conf_reg <= Databus(3 downto 0);
            end if;
				if GPIO_OUT_IN = '1' then
                GPIO_out_reg <= (GPIO_out_reg and not GPIO_conf_reg) or
                                (Databus(3 downto 0) and GPIO_conf_reg);
            end if;
        end if;
    end process;

    -- Buzzer Note Register
    process(clk, rst)
    begin
        if rst = '0' then
            BUZZ_reg <= (others => '0');
        elsif rising_edge(clk) then
            if BUZZ_IN = '1' then
                BUZZ_reg <= Databus;
            end if;
        end if;
    end process;

    -- 7-Segment Display Register
    process(clk, rst)
    begin
        if rst = '0' then
            DISP_reg <= (others => '0');
        elsif rising_edge(clk) then
            if DISP_IN = '1' then
                DISP_reg <= Databus;
            end if;
        end if;
    end process;
    
    -- Microcode counter
    process(clk, rst)
    begin
        if rst = '0' then
            step <= "000";
        elsif rising_edge(clk) then
            if HLT_sig = '1' then
                step <= step;
            elsif step = "101" then
                step <= "000";
            else
                step <= std_logic_vector(unsigned(step) + 1);
            end if;
        end if;
    end process;

    -- Control unit
    process(step, IR, ZERO_F)
    begin
        PC_OUT <= '0'; PC_CE <= '0'; JMP_sig <= '0'; AR_IN <= '0';
        RAM_IN <= '0'; RAM_OUT <= '0'; IR_IN <= '0'; OP_IN <= '0';
        OP_OUT <= '0'; A_IN <= '0'; B_IN <= '0'; GPIO_CONF_IN <= '0';
        ALU_OUT <= '0'; SUB_sig <= '0'; AND_sig <= '0';
		  GPIO_OUT_IN <= '0'; GPIO_READ <= '0'; BUZZ_IN <= '0'; DISP_IN <= '0'; HLT_sig <= '0';

        case step is
            when "000" => -- fetch
                PC_OUT <= '1';
                AR_IN <= '1';
				when "001" =>
					 null;
            when "010" => -- fetch
                RAM_OUT <= '1';
                IR_IN <= '1';
                PC_CE <= '1';
                OP_IN <= '1';
            when "011" => -- Decode
                case IR is
                    when LDA | LDB | ADD | SUB | SAND | REP | STP | DISP =>
                        RAM_OUT <= '1';
                        AR_IN <= '1';
                    when JMP =>
                        RAM_OUT <= '1';
                        JMP_sig <= '1';
						  when JMPZ =>
								if ZERO_F = '1' then
									RAM_OUT <= '1';
									JMP_sig <= '1';
								end if;
                    when LDIA =>
                        OP_OUT <= '1';
                        A_IN <= '1';
                    when LDIB =>
                        OP_OUT <= '1';
                        B_IN <= '1';
						  when CONP =>
								OP_OUT <= '1';
								GPIO_CONF_IN <= '1';
                    when TONE =>
                        OP_OUT <= '1';
                        BUZZ_IN <= '1';
                    when HLT =>
                        HLT_sig <= '1';
                    when others => null;
                end case;
				when "100" =>
					 null;
            when "101" => -- execute non immediate instructions
                case IR is
                    when LDA =>
                        RAM_OUT <= '1';
                        A_IN <= '1';
                    when LDB =>
                        RAM_OUT <= '1';
                        B_IN <= '1';
                    when ADD =>
                        ALU_OUT <= '1';
                        RAM_IN <= '1';
                    when SUB =>
                        ALU_OUT <= '1';
								SUB_sig <= '1';
                        RAM_IN <= '1';
                    when SAND =>
                        ALU_OUT <= '1';
								AND_sig <= '1';
                        RAM_IN <= '1';
                    when REP =>
                        GPIO_READ <= '1';
                        RAM_IN <= '1';
                    when STP =>
                        RAM_OUT <= '1';
                        GPIO_OUT_IN <= '1';
                    when DISP =>
                        RAM_OUT <= '1';
                        DISP_IN <= '1';
                    when others => null;
                end case;
            when others => null;
        end case;
    end process;

end Behavioral;