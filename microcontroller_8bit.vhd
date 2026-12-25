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
      -- Write your assembly program here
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