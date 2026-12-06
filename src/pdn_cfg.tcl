source $::env(SCRIPTS_DIR)/openroad/common/set_global_connections.tcl
set_global_connections

define_pdn_grid -name stdcell_grid -starts_with POWER \
    -voltage_domain CORE -pins $::env(FP_PDN_VERTICAL_LAYER)

add_pdn_stripe -grid stdcell_grid \
    -layer $::env(FP_PDN_VERTICAL_LAYER) \
    -width $::env(FP_PDN_VWIDTH) \
    -pitch $::env(FP_PDN_VPITCH) \
    -offset $::env(FP_PDN_VOFFSET) \
    -starts_with POWER

if { $::env(FP_PDN_ENABLE_RAILS) == 1 } {
    add_pdn_stripe -grid stdcell_grid \
        -layer $::env(FP_PDN_RAIL_LAYER) \
        -width $::env(FP_PDN_RAIL_WIDTH) \
        -followpins
    add_pdn_connect -grid stdcell_grid \
        -layers "$::env(FP_PDN_RAIL_LAYER) $::env(FP_PDN_VERTICAL_LAYER)"
}

add_pdn_connect -grid stdcell_grid \
    -layers "$::env(FP_PDN_VERTICAL_LAYER) $::env(FP_PDN_HORIZONTAL_LAYER)"

define_pdn_grid -name sram_macro_grid -macro \
    -instances {sram_b0 sram_b1 sram_b2 sram_b3} \
    -starts_with POWER

add_pdn_stripe -grid sram_macro_grid \
    -layer Metal2 -width 1.0 -pitch 10.0 -offset 2.0 \
    -nets "VGND" -starts_with POWER

# VDD maps to global power net VPWR
add_pdn_stripe -grid sram_macro_grid \
    -layer Metal3 -width 1.0 -pitch 10.0 -offset 3.0 \
    -nets "VPWR" -starts_with POWER

add_pdn_connect -grid sram_macro_grid -layers "Metal2 Metal3"
add_pdn_connect -grid sram_macro_grid -layers "Metal3 Metal4"
add_pdn_connect -grid sram_macro_grid -layers "Metal4 Metal5"
add_pdn_connect -grid sram_macro_grid -layers "Metal5 TopMetal1"

add_pdn_connect -grid sram_macro_grid \
    -layers "TopMetal1 $::env(FP_PDN_HORIZONTAL_LAYER)"