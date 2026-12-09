library ieee;
use ieee.std_logic_1164.all;

-- Baseboard K1-K16 are the piano keys. Core KEY1 plays the score,
-- KEY2 starts/stops recording, KEY3 replays, and KEY4 resets. SW1 enables operation.
-- The left digit shows the mode. The right digit shows the current note.
entity lab5_top is
	generic (
		G_ROW_HOLD_CYCLES : positive := 3_000;     -- 0.25 ms per row
		G_STABLE_CYCLES   : positive := 48_000;    -- 4 ms piano key debounce
		G_CONTROL_STABLE_CYCLES : positive := 96_000; -- 8 ms mode key debounce
		G_BEAT_CYCLES     : positive := 3_600_000; -- 300 ms per beat
		G_GAP_CYCLES      : positive := 480_000;   -- 40 ms note gap
		G_MS_CYCLES       : positive := 12_000;
		G_LIMIT_MS        : positive range 1 to 30_000 := 30_000;
		G_PULSE_DIVISOR   : positive range 2 to 32 := 24 -- 1/24 high time
	);
	port (
		clk         : in  std_logic;
		sw1_enable  : in  std_logic;
		sw2_raw     : in  std_logic := '0';
		sw3_raw     : in  std_logic := '0';
		btn_n       : in  std_logic_vector(3 downto 0);
		col_n       : in  std_logic_vector(3 downto 0);
		row_n       : out std_logic_vector(3 downto 0);
		beep        : out std_logic;
		seg_left    : out std_logic_vector(6 downto 0);
		seg_right   : out std_logic_vector(6 downto 0);
		dig_left_n  : out std_logic;
		dig_right_n : out std_logic;
		led_full_n  : out std_logic_vector(6 downto 0);
		led8_n      : out std_logic
	);
end entity;

architecture rtl of lab5_top is
	signal reset_pipe : std_logic_vector(1 downto 0) := "11";
	signal rst : std_logic;
	signal sw3_meta, sw3_sync : std_logic := '0';
	signal sw2_meta, sw2_sync : std_logic := '0';
	signal sw_meta, enabled : std_logic := '0';
	signal input_armed : std_logic := '0';
	signal quiet_ticks : natural range 0 to 8 * G_ROW_HOLD_CYCLES - 1 := 0;
	signal audio_pulse, released : std_logic;
	signal btn_meta, btn_sync : std_logic_vector(2 downto 0) := (others => '1');
	signal matrix_keys, clean_matrix : std_logic_vector(15 downto 0);
	signal prev_matrix : std_logic_vector(15 downto 0) := (others => '0');
	signal ctrl_raw, ctrl_clean : std_logic_vector(2 downto 0);
	signal prev_ctrl, press_ctrl : std_logic_vector(2 downto 0) := (others => '0');
	signal key_note : natural range 0 to 16 := 0;
	signal pressed_pitch, note_value : natural range 0 to 16;
	signal right_segments : std_logic_vector(6 downto 0);
	signal display_note : natural range 0 to 15;
	signal display_mode : natural range 0 to 15;
	signal mode_value : natural range 0 to 3;
	signal ambiguous_keys, buffer_full, rhythm_adjusted : std_logic;
	signal rhythm_leds : std_logic_vector(6 downto 0);
begin
	-- KEY4 is active low. Assert immediately
	-- and release through two clocked stages.
	process(clk, btn_n)
	begin
		if btn_n(3) = '0' then
			reset_pipe <= "11";
		elsif rising_edge(clk) then
			reset_pipe <= reset_pipe(0) & '0';
		end if;
	end process;
	rst <= reset_pipe(1);

	process(clk)
	begin
		if rising_edge(clk) then
			sw_meta <= sw1_enable;
			enabled <= sw_meta;
			sw2_meta <= sw2_raw;
			sw2_sync <= sw2_meta;
			sw3_meta <= sw3_raw;
			sw3_sync <= sw3_meta;
		end if;
	end process;

	-- Two complete scan frames cover a contact held just before re-enable.
	process(clk, rst)
	begin
		if rst = '1' then
			quiet_ticks <= 0;
			input_armed <= '0';
		elsif rising_edge(clk) then
			if enabled = '0' then
				quiet_ticks <= 0;
				input_armed <= '0';
			elsif input_armed = '0' then
				if matrix_keys /= x"0000" or clean_matrix /= x"0000" or
				   btn_sync /= "111" or ctrl_clean /= "000" then
					quiet_ticks <= 0;
				elsif quiet_ticks = 8 * G_ROW_HOLD_CYCLES - 1 then
					input_armed <= '1';
				else
					quiet_ticks <= quiet_ticks + 1;
				end if;
			end if;
		end if;
	end process;

	process(clk, rst)
	begin
		if rst = '1' then
			btn_meta <= (others => '1');
			btn_sync <= (others => '1');
			prev_ctrl <= (others => '0');
		elsif rising_edge(clk) then
			btn_meta <= btn_n(2 downto 0);
			btn_sync <= btn_meta;
			prev_ctrl <= ctrl_clean;
		end if;
	end process;

	scan : entity work.matrix_scan
		generic map (G_ROW_HOLD_CYCLES => G_ROW_HOLD_CYCLES)
		port map (clk => clk, rst => rst, col_n => col_n, row_n => row_n,
				  raw_keys => matrix_keys);

	debounce_matrix : entity work.key_debounce
		generic map (G_WIDTH => 16, G_STABLE_CYCLES => G_STABLE_CYCLES)
		port map (clk => clk, rst => rst, raw_keys => matrix_keys, clean_keys => clean_matrix);

	ctrl_raw <= not btn_sync;
	debounce_controls : entity work.key_debounce
		generic map (G_WIDTH => 3, G_STABLE_CYCLES => G_CONTROL_STABLE_CYCLES)
		port map (clk => clk, rst => rst, raw_keys => ctrl_raw, clean_keys => ctrl_clean);
	press_ctrl <= ctrl_clean and not prev_ctrl
		when enabled = '1' and input_armed = '1' else "000";

	-- Accept one new stable key even if the previous key is still down.
	-- Three or more active contacts may include a matrix ghost. Multiple
	-- new contacts in one scan have no reliable musical ordering.
	process(clean_matrix, prev_matrix, enabled, input_armed)
		variable down_count : natural range 0 to 16;
		variable new_count : natural range 0 to 16;
		variable pitch : natural range 0 to 16;
	begin
		down_count := 0;
		new_count := 0;
		pitch := 0;
		for k in 0 to 15 loop
			if clean_matrix(k) = '1' then
				down_count := down_count + 1;
				if prev_matrix(k) = '0' then
					new_count := new_count + 1;
					pitch := k + 1;
				end if;
			end if;
		end loop;
		ambiguous_keys <= '0';
		pressed_pitch <= 0;
		if down_count > 2 or new_count > 1 then
			ambiguous_keys <= '1';
		elsif new_count = 1 and enabled = '1' and input_armed = '1' then
			pressed_pitch <= pitch;
		end if;
	end process;

	process(clk, rst)
	begin
		if rst = '1' then
			prev_matrix <= (others => '0');
			key_note <= 0;
		elsif rising_edge(clk) then
			prev_matrix <= clean_matrix;
			if enabled = '0' or ambiguous_keys = '1' then
				key_note <= 0;
			elsif pressed_pitch /= 0 then
				key_note <= pressed_pitch;
			elsif key_note /= 0 then
				-- Release stops this pitch. An older held key stays silent.
				if clean_matrix(key_note - 1) = '0' then
					key_note <= 0;
				end if;
			end if;
		end if;
	end process;

	process(key_note, clean_matrix, ambiguous_keys)
	begin
		released <= '0';
		if key_note /= 0 then
			if ambiguous_keys = '1' or clean_matrix(key_note - 1) = '0' then
				released <= '1';
			end if;
		end if;
	end process;

	control : entity work.piano_control
		generic map (G_BEAT_CYCLES => G_BEAT_CYCLES, G_GAP_CYCLES => G_GAP_CYCLES,
				     G_MS_CYCLES => G_MS_CYCLES, G_LIMIT_MS => G_LIMIT_MS)
		port map (clk => clk, rst => rst, enabled => enabled, original_mode => sw2_sync, rhythm_mode => sw3_sync, released => released, auto_press => press_ctrl(0),
				  rec_press => press_ctrl(1), play_press => press_ctrl(2), pressed_pitch => pressed_pitch,
				  key_note => key_note, mode_value => mode_value, note_value => note_value,
				  buffer_full => buffer_full, rhythm_leds => rhythm_leds, rhythm_adjusted => rhythm_adjusted);

	tone : entity work.tone_square
		generic map (G_PULSE_DIVISOR => G_PULSE_DIVISOR)
		port map (clk => clk, rst => rst, note => note_value, beep => audio_pulse);
	beep <= audio_pulse when enabled = '1' else '0';

	display_mode <= mode_value;
	left_digit : entity work.seg7_decode
		port map (value => display_mode, segments => seg_left);
	display_note <= 0 when note_value = 16 else note_value;
	right_digit : entity work.seg7_decode
		port map (value => display_note, segments => right_segments);
	seg_right <= (others => '0') when note_value = 0 else right_segments;
	dig_left_n <= '0';
	dig_right_n <= '0';
	led_full_n <= not rhythm_leds when rhythm_leds(6) = '1' else (others => not buffer_full);
	led8_n <= not rhythm_adjusted; -- Core-board LED8 is active low.
end architecture;

