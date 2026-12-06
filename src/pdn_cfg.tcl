define_pdn_grid \
    -name sram_macro_grid \
    -macro \
    -instances {sram_b0 sram_b1 sram_b2 sram_b3} \
    -starts_with POWER \
    -voltage_domains {CORE}

add_pdn_connect \
    -grid sram_macro_grid \
    -layers {Metal4 Metal5}

add_pdn_connect \
    -grid sram_macro_grid \
    -layers {Metal5 TopMetal1}

define_pdn_grid \
    -name stdcell_grid \
    -starts_with POWER \
    -voltage_domains {CORE}

add_pdn_stripe \
    -grid stdcell_grid \
    -layer Metal1 \
    -width 0.17 \
    -pitch 1.8 \
    -offset 0 \
    -followpins

add_pdn_stripe \
    -grid stdcell_grid \
    -layer Metal4 \
    -width 0.48 \
    -pitch 30 \
    -offset 15

add_pdn_stripe \
    -grid stdcell_grid \
    -layer Metal5 \
    -width 0.48 \
    -pitch 30 \
    -offset 15

add_pdn_connect \
    -grid stdcell_grid \
    -layers {Metal1 Metal4}

add_pdn_connect \
    -grid stdcell_grid \
    -layers {Metal4 Metal5}

add_pdn_connect \
    -grid sram_macro_grid \
    -layers {Metal4 Metal4}