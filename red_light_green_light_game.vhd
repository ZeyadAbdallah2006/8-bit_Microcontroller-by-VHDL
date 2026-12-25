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
      0 => "00000000000111001", --   0: CONP 3 -- gpio(1..0)=OUT (LEDs), gpio(3..2)=IN (button)
      1 => "00001010111101011", --   1: STP CONST_GREEN_LED(350) -- Active-low: Red LED OFF (Green Light), Status LED OFF
      2 => "00000000000001101", --   2: TONE 0 -- Silence buzzer
      3 => "00000000001100010", --   3: LDIA 6 -- 6 button presses during Green Light to win
      4 => "00000000000000011", --   4: LDIB 0
      5 => "00001011000010100", --   5: ADD VAR_SCORE_LEFT(353)
      6 => "00000000000000010", --   6: LDIA 0 -- Score starts at 0
      7 => "00000000000000011", --   7: LDIB 0
      8 => "00001011001110100", --   8: ADD VAR_SCORE(359)
      9 => "00001011001111110", --   9: DISP VAR_SCORE(359) -- Show S-00 on 7-seg
     10 => "00000000001000010", --  10: LDIA 4 -- Button prev = released (bit 2 = 1)
     11 => "00000000000000011", --  11: LDIB 0
     12 => "00001011000100100", --  12: ADD VAR_BTN_PREV(354)
     13 => "00000000000000010", --  13: LDIA 0
     14 => "00000000000000011", --  14: LDIB 0
     15 => "00001011001100100", --  15: ADD VAR_GAP_FLAG(358)
     16 => "00001010111101011", --  16: STP CONST_GREEN_LED(350) -- GREEN LIGHT: Red LED OFF
     17 => "00000000010001101", --  17: TONE 8 -- Play B4 (Mu-)
     18 => "00000000001100010", --  18: LDIA 6 -- duration = 6
     19 => "00000000000000011", --  19: LDIB 0
     20 => "00001011001010100", --  20: ADD VAR_WAIT_CNT(357)
     21 => "00000000110010010", --  21: LDIA _ret_g_1(25) -- return -> _ret_g_1
     22 => "00000000000000011", --  22: LDIB 0
     23 => "00001001010000100", --  23: ADD GREEN_RET(296)
     24 => "00000111110010111", --  24: JMP GREEN_POLL_LOOP(249)
     25 => "00000000010111101", --  25: TONE 11 -- Play E5 (-gung-)
     26 => "00000000010010010", --  26: LDIA 9 -- duration = 9
     27 => "00000000000000011", --  27: LDIB 0
     28 => "00001011001010100", --  28: ADD VAR_WAIT_CNT(357)
     29 => "00000001000010010", --  29: LDIA _ret_g_2(33) -- return -> _ret_g_2
     30 => "00000000000000011", --  30: LDIB 0
     31 => "00001001010000100", --  31: ADD GREEN_RET(296)
     32 => "00000111110010111", --  32: JMP GREEN_POLL_LOOP(249)
     33 => "00000000010111101", --  33: TONE 11 -- Play E5 (-hwa)
     34 => "00000000001100010", --  34: LDIA 6 -- duration = 6
     35 => "00000000000000011", --  35: LDIB 0
     36 => "00001011001010100", --  36: ADD VAR_WAIT_CNT(357)
     37 => "00000001010010010", --  37: LDIA _ret_g_3(41) -- return -> _ret_g_3
     38 => "00000000000000011", --  38: LDIB 0
     39 => "00001001010000100", --  39: ADD GREEN_RET(296)
     40 => "00000111110010111", --  40: JMP GREEN_POLL_LOOP(249)
     41 => "00000000010111101", --  41: TONE 11 -- Play E5 (kko-)
     42 => "00000000010010010", --  42: LDIA 9 -- duration = 9
     43 => "00000000000000011", --  43: LDIB 0
     44 => "00001011001010100", --  44: ADD VAR_WAIT_CNT(357)
     45 => "00000001100010010", --  45: LDIA _ret_g_4(49) -- return -> _ret_g_4
     46 => "00000000000000011", --  46: LDIB 0
     47 => "00001001010000100", --  47: ADD GREEN_RET(296)
     48 => "00000111110010111", --  48: JMP GREEN_POLL_LOOP(249)
     49 => "00000000010101101", --  49: TONE 10 -- Play D5 (-chi)
     50 => "00000000001100010", --  50: LDIA 6 -- duration = 6
     51 => "00000000000000011", --  51: LDIB 0
     52 => "00001011001010100", --  52: ADD VAR_WAIT_CNT(357)
     53 => "00000001110010010", --  53: LDIA _ret_g_5(57) -- return -> _ret_g_5
     54 => "00000000000000011", --  54: LDIB 0
     55 => "00001001010000100", --  55: ADD GREEN_RET(296)
     56 => "00000111110010111", --  56: JMP GREEN_POLL_LOOP(249)
     57 => "00000000010111101", --  57: TONE 11 -- Play E5 (pi-)
     58 => "00000000010010010", --  58: LDIA 9 -- duration = 9
     59 => "00000000000000011", --  59: LDIB 0
     60 => "00001011001010100", --  60: ADD VAR_WAIT_CNT(357)
     61 => "00000010000010010", --  61: LDIA _ret_g_6(65) -- return -> _ret_g_6
     62 => "00000000000000011", --  62: LDIB 0
     63 => "00001001010000100", --  63: ADD GREEN_RET(296)
     64 => "00000111110010111", --  64: JMP GREEN_POLL_LOOP(249)
     65 => "00000000010111101", --  65: TONE 11 -- Play E5 (-eot-)
     66 => "00000000001100010", --  66: LDIA 6 -- duration = 6
     67 => "00000000000000011", --  67: LDIB 0
     68 => "00001011001010100", --  68: ADD VAR_WAIT_CNT(357)
     69 => "00000010010010010", --  69: LDIA _ret_g_7(73) -- return -> _ret_g_7
     70 => "00000000000000011", --  70: LDIB 0
     71 => "00001001010000100", --  71: ADD GREEN_RET(296)
     72 => "00000111110010111", --  72: JMP GREEN_POLL_LOOP(249)
     73 => "00000000010011101", --  73: TONE 9 -- Play C5 (-seum-)
     74 => "00000000001100010", --  74: LDIA 6 -- duration = 6
     75 => "00000000000000011", --  75: LDIB 0
     76 => "00001011001010100", --  76: ADD VAR_WAIT_CNT(357)
     77 => "00000010100010010", --  77: LDIA _ret_g_8(81) -- return -> _ret_g_8
     78 => "00000000000000011", --  78: LDIB 0
     79 => "00001001010000100", --  79: ADD GREEN_RET(296)
     80 => "00000111110010111", --  80: JMP GREEN_POLL_LOOP(249)
     81 => "00000000010101101", --  81: TONE 10 -- Play D5 (-ni-)
     82 => "00000000001100010", --  82: LDIA 6 -- duration = 6
     83 => "00000000000000011", --  83: LDIB 0
     84 => "00001011001010100", --  84: ADD VAR_WAIT_CNT(357)
     85 => "00000010110010010", --  85: LDIA _ret_g_9(89) -- return -> _ret_g_9
     86 => "00000000000000011", --  86: LDIB 0
     87 => "00001001010000100", --  87: ADD GREEN_RET(296)
     88 => "00000111110010111", --  88: JMP GREEN_POLL_LOOP(249)
     89 => "00000000010111101", --  89: TONE 11 -- Play E5 (-da!)
     90 => "00000000011100010", --  90: LDIA 14 -- duration = 14
     91 => "00000000000000011", --  91: LDIB 0
     92 => "00001011001010100", --  92: ADD VAR_WAIT_CNT(357)
     93 => "00000011000010010", --  93: LDIA _ret_g_10(97) -- return -> _ret_g_10
     94 => "00000000000000011", --  94: LDIB 0
     95 => "00001001010000100", --  95: ADD GREEN_RET(296)
     96 => "00000111110010111", --  96: JMP GREEN_POLL_LOOP(249)
     97 => "00001010111111011", --  97: STP CONST_RED_LED(351) -- RED LIGHT ON + grace period
     98 => "00000000000001101", --  98: TONE 0 -- Tone REST
     99 => "00000000111100010", --  99: LDIA 30 -- wait = 30
    100 => "00000000000000011", -- 100: LDIB 0
    101 => "00001011001010100", -- 101: ADD VAR_WAIT_CNT(357)
    102 => "00000011010100010", -- 102: LDIA _ret_w_11(106) -- return -> _ret_w_11
    103 => "00000000000000011", -- 103: LDIB 0
    104 => "00001001011100100", -- 104: ADD SIMPLE_WAIT_RET(302)
    105 => "00001001010010111", -- 105: JMP SIMPLE_WAIT_LOOP(297)
    106 => "00000011110000010", -- 106: LDIA 120 -- ~2.3s Red Light monitor
    107 => "00000000000000011", -- 107: LDIB 0
    108 => "00001011001010100", -- 108: ADD VAR_WAIT_CNT(357)
    109 => "00001011000111010", -- 109: REP VAR_GPIO_TMP(355) -- Read gpio_port
    110 => "00001011000110000", -- 110: LDA VAR_GPIO_TMP(355)
    111 => "00000000001000011", -- 111: LDIB 4 -- Mask bit 2 (button, active-low)
    112 => "00001011001000110", -- 112: SAND VAR_BTN_CURR(356)
    113 => "00000101001101000", -- 113: JMPZ LOSE_STATE(166) -- Button pressed during Red Light -> CAUGHT!
    114 => "00001011001010000", -- 114: LDA VAR_WAIT_CNT(357)
    115 => "00000000000010011", -- 115: LDIB 1
    116 => "00001011001010101", -- 116: SUB VAR_WAIT_CNT(357)
    117 => "00000000100001000", -- 117: JMPZ GREEN_LIGHT_START(16) -- Survived Red Light -> next Green Light
    118 => "00000011011010111", -- 118: JMP RED_MONITOR_LOOP(109)
    119 => "00001011010001110", -- 119: DISP CONST_DISP_WIN(360) -- Show PASS on 7-seg
    120 => "00001011000001011", -- 120: STP CONST_WIN_LED(352) -- WIN fanfare C5
    121 => "00000000010011101", -- 121: TONE 9 -- Tone C5
    122 => "00000000011100010", -- 122: LDIA 14 -- wait = 14
    123 => "00000000000000011", -- 123: LDIB 0
    124 => "00001011001010100", -- 124: ADD VAR_WAIT_CNT(357)
    125 => "00000100000010010", -- 125: LDIA _ret_w_12(129) -- return -> _ret_w_12
    126 => "00000000000000011", -- 126: LDIB 0
    127 => "00001001011100100", -- 127: ADD SIMPLE_WAIT_RET(302)
    128 => "00001001010010111", -- 128: JMP SIMPLE_WAIT_LOOP(297)
    129 => "00001010111101011", -- 129: STP CONST_GREEN_LED(350) -- WIN fanfare E5
    130 => "00000000010111101", -- 130: TONE 11 -- Tone E5
    131 => "00000000011100010", -- 131: LDIA 14 -- wait = 14
    132 => "00000000000000011", -- 132: LDIB 0
    133 => "00001011001010100", -- 133: ADD VAR_WAIT_CNT(357)
    134 => "00000100010100010", -- 134: LDIA _ret_w_13(138) -- return -> _ret_w_13
    135 => "00000000000000011", -- 135: LDIB 0
    136 => "00001001011100100", -- 136: ADD SIMPLE_WAIT_RET(302)
    137 => "00001001010010111", -- 137: JMP SIMPLE_WAIT_LOOP(297)
    138 => "00001011000001011", -- 138: STP CONST_WIN_LED(352) -- WIN fanfare G5
    139 => "00000000011011101", -- 139: TONE 13 -- Tone G5
    140 => "00000000011100010", -- 140: LDIA 14 -- wait = 14
    141 => "00000000000000011", -- 141: LDIB 0
    142 => "00001011001010100", -- 142: ADD VAR_WAIT_CNT(357)
    143 => "00000100100110010", -- 143: LDIA _ret_w_14(147) -- return -> _ret_w_14
    144 => "00000000000000011", -- 144: LDIB 0
    145 => "00001001011100100", -- 145: ADD SIMPLE_WAIT_RET(302)
    146 => "00001001010010111", -- 146: JMP SIMPLE_WAIT_LOOP(297)
    147 => "00001011000001011", -- 147: STP CONST_WIN_LED(352) -- WIN fanfare C6
    148 => "00000000100001101", -- 148: TONE 16 -- Tone C6
    149 => "00000001010000010", -- 149: LDIA 40 -- wait = 40
    150 => "00000000000000011", -- 150: LDIB 0
    151 => "00001011001010100", -- 151: ADD VAR_WAIT_CNT(357)
    152 => "00000100111000010", -- 152: LDIA _ret_w_15(156) -- return -> _ret_w_15
    153 => "00000000000000011", -- 153: LDIB 0
    154 => "00001001011100100", -- 154: ADD SIMPLE_WAIT_RET(302)
    155 => "00001001010010111", -- 155: JMP SIMPLE_WAIT_LOOP(297)
    156 => "00001010111101011", -- 156: STP CONST_GREEN_LED(350) -- Pause before new game
    157 => "00000000000001101", -- 157: TONE 0 -- Tone REST
    158 => "00000011110000010", -- 158: LDIA 120 -- wait = 120
    159 => "00000000000000011", -- 159: LDIB 0
    160 => "00001011001010100", -- 160: ADD VAR_WAIT_CNT(357)
    161 => "00000101001010010", -- 161: LDIA _ret_w_16(165) -- return -> _ret_w_16
    162 => "00000000000000011", -- 162: LDIB 0
    163 => "00001001011100100", -- 163: ADD SIMPLE_WAIT_RET(302)
    164 => "00001001010010111", -- 164: JMP SIMPLE_WAIT_LOOP(297)
    165 => "00000000000110111", -- 165: JMP NEW_GAME(3)
    166 => "00001011010011110", -- 166: DISP CONST_DISP_LOSE(361) -- Show LOSE on 7-seg
    167 => "00001010111111011", -- 167: STP CONST_RED_LED(351) -- Alarm high
    168 => "00000000100101101", -- 168: TONE 18 -- Tone ALARM
    169 => "00000000010100010", -- 169: LDIA 10 -- wait = 10
    170 => "00000000000000011", -- 170: LDIB 0
    171 => "00001011001010100", -- 171: ADD VAR_WAIT_CNT(357)
    172 => "00000101100000010", -- 172: LDIA _ret_w_17(176) -- return -> _ret_w_17
    173 => "00000000000000011", -- 173: LDIB 0
    174 => "00001001011100100", -- 174: ADD SIMPLE_WAIT_RET(302)
    175 => "00001001010010111", -- 175: JMP SIMPLE_WAIT_LOOP(297)
    176 => "00001010111101011", -- 176: STP CONST_GREEN_LED(350) -- Alarm low
    177 => "00000000100011101", -- 177: TONE 17 -- Tone BUZZ
    178 => "00000000010100010", -- 178: LDIA 10 -- wait = 10
    179 => "00000000000000011", -- 179: LDIB 0
    180 => "00001011001010100", -- 180: ADD VAR_WAIT_CNT(357)
    181 => "00000101110010010", -- 181: LDIA _ret_w_18(185) -- return -> _ret_w_18
    182 => "00000000000000011", -- 182: LDIB 0
    183 => "00001001011100100", -- 183: ADD SIMPLE_WAIT_RET(302)
    184 => "00001001010010111", -- 184: JMP SIMPLE_WAIT_LOOP(297)
    185 => "00001010111111011", -- 185: STP CONST_RED_LED(351) -- Alarm high
    186 => "00000000100101101", -- 186: TONE 18 -- Tone ALARM
    187 => "00000000010100010", -- 187: LDIA 10 -- wait = 10
    188 => "00000000000000011", -- 188: LDIB 0
    189 => "00001011001010100", -- 189: ADD VAR_WAIT_CNT(357)
    190 => "00000110000100010", -- 190: LDIA _ret_w_19(194) -- return -> _ret_w_19
    191 => "00000000000000011", -- 191: LDIB 0
    192 => "00001001011100100", -- 192: ADD SIMPLE_WAIT_RET(302)
    193 => "00001001010010111", -- 193: JMP SIMPLE_WAIT_LOOP(297)
    194 => "00001010111101011", -- 194: STP CONST_GREEN_LED(350) -- Alarm low
    195 => "00000000100011101", -- 195: TONE 17 -- Tone BUZZ
    196 => "00000000010100010", -- 196: LDIA 10 -- wait = 10
    197 => "00000000000000011", -- 197: LDIB 0
    198 => "00001011001010100", -- 198: ADD VAR_WAIT_CNT(357)
    199 => "00000110010110010", -- 199: LDIA _ret_w_20(203) -- return -> _ret_w_20
    200 => "00000000000000011", -- 200: LDIB 0
    201 => "00001001011100100", -- 201: ADD SIMPLE_WAIT_RET(302)
    202 => "00001001010010111", -- 202: JMP SIMPLE_WAIT_LOOP(297)
    203 => "00001010111111011", -- 203: STP CONST_RED_LED(351) -- Sad G4
    204 => "00000000001101101", -- 204: TONE 6 -- Tone G4
    205 => "00000000110100010", -- 205: LDIA 26 -- wait = 26
    206 => "00000000000000011", -- 206: LDIB 0
    207 => "00001011001010100", -- 207: ADD VAR_WAIT_CNT(357)
    208 => "00000110101000010", -- 208: LDIA _ret_w_21(212) -- return -> _ret_w_21
    209 => "00000000000000011", -- 209: LDIB 0
    210 => "00001001011100100", -- 210: ADD SIMPLE_WAIT_RET(302)
    211 => "00001001010010111", -- 211: JMP SIMPLE_WAIT_LOOP(297)
    212 => "00001010111101011", -- 212: STP CONST_GREEN_LED(350) -- Sad F#4
    213 => "00000000001011101", -- 213: TONE 5 -- Tone FS4
    214 => "00000000110100010", -- 214: LDIA 26 -- wait = 26
    215 => "00000000000000011", -- 215: LDIB 0
    216 => "00001011001010100", -- 216: ADD VAR_WAIT_CNT(357)
    217 => "00000110111010010", -- 217: LDIA _ret_w_22(221) -- return -> _ret_w_22
    218 => "00000000000000011", -- 218: LDIB 0
    219 => "00001001011100100", -- 219: ADD SIMPLE_WAIT_RET(302)
    220 => "00001001010010111", -- 220: JMP SIMPLE_WAIT_LOOP(297)
    221 => "00001010111111011", -- 221: STP CONST_RED_LED(351) -- Sad F4
    222 => "00000000001001101", -- 222: TONE 4 -- Tone F4
    223 => "00000000110100010", -- 223: LDIA 26 -- wait = 26
    224 => "00000000000000011", -- 224: LDIB 0
    225 => "00001011001010100", -- 225: ADD VAR_WAIT_CNT(357)
    226 => "00000111001100010", -- 226: LDIA _ret_w_23(230) -- return -> _ret_w_23
    227 => "00000000000000011", -- 227: LDIB 0
    228 => "00001001011100100", -- 228: ADD SIMPLE_WAIT_RET(302)
    229 => "00001001010010111", -- 229: JMP SIMPLE_WAIT_LOOP(297)
    230 => "00001010111111011", -- 230: STP CONST_RED_LED(351) -- Sad E4
    231 => "00000000000111101", -- 231: TONE 3 -- Tone E4
    232 => "00000001101110010", -- 232: LDIA 55 -- wait = 55
    233 => "00000000000000011", -- 233: LDIB 0
    234 => "00001011001010100", -- 234: ADD VAR_WAIT_CNT(357)
    235 => "00000111011110010", -- 235: LDIA _ret_w_24(239) -- return -> _ret_w_24
    236 => "00000000000000011", -- 236: LDIB 0
    237 => "00001001011100100", -- 237: ADD SIMPLE_WAIT_RET(302)
    238 => "00001001010010111", -- 238: JMP SIMPLE_WAIT_LOOP(297)
    239 => "00001010111101011", -- 239: STP CONST_GREEN_LED(350) -- Pause before new game
    240 => "00000000000001101", -- 240: TONE 0 -- Tone REST
    241 => "00000011110000010", -- 241: LDIA 120 -- wait = 120
    242 => "00000000000000011", -- 242: LDIB 0
    243 => "00001011001010100", -- 243: ADD VAR_WAIT_CNT(357)
    244 => "00000111110000010", -- 244: LDIA _ret_w_25(248) -- return -> _ret_w_25
    245 => "00000000000000011", -- 245: LDIB 0
    246 => "00001001011100100", -- 246: ADD SIMPLE_WAIT_RET(302)
    247 => "00001001010010111", -- 247: JMP SIMPLE_WAIT_LOOP(297)
    248 => "00000000000110111", -- 248: JMP NEW_GAME(3)
    249 => "00001011000111010", -- 249: REP VAR_GPIO_TMP(355) -- Poll gpio_port
    250 => "00001011000110000", -- 250: LDA VAR_GPIO_TMP(355)
    251 => "00000000001000011", -- 251: LDIB 4 -- Mask bit 2 (button)
    252 => "00001011001000110", -- 252: SAND VAR_BTN_CURR(356)
    253 => "00001000000111000", -- 253: JMPZ BTN_IS_DOWN(259)
    254 => "00000000001000010", -- 254: LDIA 4 -- Button released
    255 => "00000000000000011", -- 255: LDIB 0
    256 => "00001011000100100", -- 256: ADD VAR_BTN_PREV(354)
    257 => "00001010111101011", -- 257: STP CONST_GREEN_LED(350) -- Red LED OFF, Status LED OFF
    258 => "00001000101000111", -- 258: JMP GREEN_TICK_DEC(276)
    259 => "00001011000100000", -- 259: LDA VAR_BTN_PREV(354)
    260 => "00000000001000011", -- 260: LDIB 4
    261 => "00001011000110101", -- 261: SUB VAR_GPIO_TMP(355) -- ZERO_F=1 if prev was released (new press)
    262 => "00001000010001000", -- 262: JMPZ NEW_PRESS(264)
    263 => "00001000101000111", -- 263: JMP GREEN_TICK_DEC(276) -- Still held -> ignore repeat
    264 => "00000000000000010", -- 264: LDIA 0 -- Mark button pressed
    265 => "00000000000000011", -- 265: LDIB 0
    266 => "00001011000100100", -- 266: ADD VAR_BTN_PREV(354)
    267 => "00001011000001011", -- 267: STP CONST_WIN_LED(352) -- Blink Status LED1 ON on press
    268 => "00001011001110000", -- 268: LDA VAR_SCORE(359)
    269 => "00000000000010011", -- 269: LDIB 1
    270 => "00001011001110100", -- 270: ADD VAR_SCORE(359) -- Increment score
    271 => "00001011001111110", -- 271: DISP VAR_SCORE(359) -- Update score on 7-seg
    272 => "00001011000010000", -- 272: LDA VAR_SCORE_LEFT(353)
    273 => "00000000000010011", -- 273: LDIB 1
    274 => "00001011000010101", -- 274: SUB VAR_SCORE_LEFT(353) -- Decrement remaining presses
    275 => "00000011101111000", -- 275: JMPZ WIN_STATE(119) -- Goal reached -> WIN!
    276 => "00001011001010000", -- 276: LDA VAR_WAIT_CNT(357)
    277 => "00000000000010011", -- 277: LDIB 1
    278 => "00001011001010101", -- 278: SUB VAR_WAIT_CNT(357)
    279 => "00001000110011000", -- 279: JMPZ GREEN_PHASE_DONE(281)
    280 => "00000111110010111", -- 280: JMP GREEN_POLL_LOOP(249)
    281 => "00001011001100000", -- 281: LDA VAR_GAP_FLAG(358)
    282 => "00000000000010011", -- 282: LDIB 1
    283 => "00001011000110101", -- 283: SUB VAR_GPIO_TMP(355)
    284 => "00001001001011000", -- 284: JMPZ GAP_FINISHED(293)
    285 => "00000000000001101", -- 285: TONE 0 -- Brief staccato rest between notes
    286 => "00000000000010010", -- 286: LDIA 1
    287 => "00000000000000011", -- 287: LDIB 0
    288 => "00001011001100100", -- 288: ADD VAR_GAP_FLAG(358)
    289 => "00000000000100010", -- 289: LDIA 2
    290 => "00000000000000011", -- 290: LDIB 0
    291 => "00001011001010100", -- 291: ADD VAR_WAIT_CNT(357)
    292 => "00000111110010111", -- 292: JMP GREEN_POLL_LOOP(249)
    293 => "00000000000000010", -- 293: LDIA 0
    294 => "00000000000000011", -- 294: LDIB 0
    295 => "00001011001100100", -- 295: ADD VAR_GAP_FLAG(358)
    296 => "00000000000000111", -- 296: JMP 0 -- Self-modified return target
    297 => "00001011001010000", -- 297: LDA VAR_WAIT_CNT(357)
    298 => "00000000000010011", -- 298: LDIB 1
    299 => "00001011001010101", -- 299: SUB VAR_WAIT_CNT(357)
    300 => "00001001011101000", -- 300: JMPZ SIMPLE_WAIT_RET(302)
    301 => "00001001010010111", -- 301: JMP SIMPLE_WAIT_LOOP(297)
    302 => "00000000000000111", -- 302: JMP 0 -- Self-modified return target
    350 => "00000000000110000", -- 350: CONST_GREEN_LED = 3 (active-low: LED0=1 OFF [Green], LED1=1 OFF)
    351 => "00000000000100000", -- 351: CONST_RED_LED = 2 (active-low: LED0=0 ON  [Red],   LED1=1 OFF)
    352 => "00000000000010000", -- 352: CONST_WIN_LED = 1 (active-low: LED0=1 OFF [Green], LED1=0 ON)
    353 => "00000000001100000", -- 353: VAR_SCORE_LEFT = 6
    354 => "00000000001000000", -- 354: VAR_BTN_PREV = 4
    355 => "00000000000000000", -- 355: VAR_GPIO_TMP = 0
    356 => "00000000000000000", -- 356: VAR_BTN_CURR = 0
    357 => "00000000000000000", -- 357: VAR_WAIT_CNT = 0
    358 => "00000000000000000", -- 358: VAR_GAP_FLAG = 0
    359 => "00000000000000000", -- 359: VAR_SCORE = 0
    360 => "00000111111100000", -- 360: CONST_DISP_WIN = 254 (display PASS)
    361 => "00000111111110000", -- 361: CONST_DISP_LOSE = 255 (display LOSE)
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