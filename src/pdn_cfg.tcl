source $::env(SCRIPTS_DIR)/openroad/common/set_global_connections.tcl
set_global_connections

if { $::env(PDN_ENABLE_PINS) == 1 } {
    if { $::env(PDN_MULTILAYER) == 1 } {
        define_pdn_grid \
            -name stdcell_grid \
            -starts_with POWER \
            -voltage_domain CORE \
            -pins "$::env(PDN_VERTICAL_LAYER) $::env(PDN_HORIZONTAL_LAYER)"
    } else {
        define_pdn_grid \
            -name stdcell_grid \
            -starts_with POWER \
            -voltage_domain CORE \
            -pins $::env(PDN_VERTICAL_LAYER)
    }
} else {
    define_pdn_grid \
        -name stdcell_grid \
        -starts_with POWER \
        -voltage_domain CORE
}

add_pdn_stripe \
    -grid stdcell_grid \
    -layer $::env(PDN_VERTICAL_LAYER) \
    -width $::env(PDN_VWIDTH) \
    -pitch $::env(PDN_VPITCH) \
    -offset $::env(PDN_VOFFSET) \
    -spacing $::env(PDN_VSPACING) \
    -starts_with POWER

if { $::env(PDN_MULTILAYER) == 1 } {
    add_pdn_stripe \
        -grid stdcell_grid \
        -layer $::env(PDN_HORIZONTAL_LAYER) \
        -width $::env(PDN_HWIDTH) \
        -pitch $::env(PDN_HPITCH) \
        -offset $::env(PDN_HOFFSET) \
        -spacing $::env(PDN_HSPACING) \
        -starts_with POWER

    add_pdn_connect \
        -grid stdcell_grid \
        -layers "$::env(PDN_VERTICAL_LAYER) $::env(PDN_HORIZONTAL_LAYER)"
}

if { $::env(PDN_ENABLE_RAILS) == 1 } {
    add_pdn_stripe \
        -grid stdcell_grid \
        -layer $::env(PDN_RAIL_LAYER) \
        -width $::env(PDN_RAIL_WIDTH) \
        -offset $::env(PDN_RAIL_OFFSET) \
        -followpins

    add_pdn_connect \
        -grid stdcell_grid \
        -layers "$::env(PDN_RAIL_LAYER) $::env(PDN_VERTICAL_LAYER)"
}

if { $::env(PDN_CONNECT_MACROS_TO_GRID) == 1 } {
    define_pdn_grid \
        -macro \
        -default \
        -name macro_grid \
        -starts_with POWER \
        -halo "$::env(PDN_HORIZONTAL_HALO) $::env(PDN_VERTICAL_HALO)"

    add_pdn_connect \
        -grid macro_grid \
        -layers "Metal3 $::env(PDN_VERTICAL_LAYER)"

    if { $::env(PDN_MULTILAYER) == 1 } {
        add_pdn_connect \
            -grid macro_grid \
            -layers "$::env(PDN_VERTICAL_LAYER) $::env(PDN_HORIZONTAL_LAYER)"
    }
}
