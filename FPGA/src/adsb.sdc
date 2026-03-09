# 27 MHz Takt definieren (Periode: 1 / 27 MHz = 37.037 ns)
create_clock -name clk_i -period 37.037 -waveform {0 18.518} [get_ports {clk_i}]