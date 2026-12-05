source $::env(SCRIPTS_DIR)/openroad/common/set_global_connections.tcl
set_global_connections

set v_layer "Metal4"
if {[info exists ::env(FP_PDN_VERTICAL_LAYER)]} {
    set v_layer $::env(FP_PDN_VERTICAL_LAYER)
} elseif {[info exists ::env(PDN_VERTICAL_LAYER)]} {
    set v_layer $::env(PDN_VERTICAL_LAYER)
}

# Resolve pitch, width, offset safely
set v_pitch 38.87
if {[info exists ::env(PDN_VPITCH)]} {
    set v_pitch $::env(PDN_VPITCH)
} elseif {[info exists ::env(FP_PDN_VPITCH)]} {
    set v_pitch $::env(FP_PDN_VPITCH)
}

set v_width 1.6
if {[info exists ::env(PDN_VWIDTH)]} {
    set v_width $::env(PDN_VWIDTH)
} elseif {[info exists ::env(FP_PDN_VWIDTH)]} {
    set v_width $::env(FP_PDN_VWIDTH)
}

set v_offset 2.0
if {[info exists ::env(PDN_VOFFSET)]} {
    set v_offset $::env(PDN_VOFFSET)
} elseif {[info exists ::env(FP_PDN_VOFFSET)]} {
    set v_offset $::env(FP_PDN_VOFFSET)
}

# Resolve macro halos safely
set h_halo 2.0
if {[info exists ::env(PDN_HORIZONTAL_HALO)]} {
    set h_halo $::env(PDN_HORIZONTAL_HALO)
} elseif {[info exists ::env(FP_PDN_HORIZONTAL_HALO)]} {
    set h_halo $::env(FP_PDN_HORIZONTAL_HALO)
} elseif {[info exists ::env(FP_MACRO_HORIZONTAL_HALO)]} {
    set h_halo $::env(FP_MACRO_HORIZONTAL_HALO)
}

set v_halo 10.0
if {[info exists ::env(PDN_VERTICAL_HALO)]} {
    set v_halo $::env(PDN_VERTICAL_HALO)
} elseif {[info exists ::env(FP_PDN_VERTICAL_HALO)]} {
    set v_halo $::env(FP_PDN_VERTICAL_HALO)
} elseif {[info exists ::env(FP_MACRO_VERTICAL_HALO)]} {
    set v_halo $::env(FP_MACRO_VERTICAL_HALO)
}

define_pdn_grid \
    -name stdcell_grid \
    -starts_with POWER \
    -voltage_domain CORE \
    -pins $v_layer

add_pdn_stripe \
    -grid stdcell_grid \
    -layer $v_layer \
    -width $v_width \
    -pitch $v_pitch \
    -offset $v_offset \
    -starts_with POWER

set enable_rails 1
if {[info exists ::env(FP_PDN_ENABLE_RAILS)]} {
    set enable_rails $::env(FP_PDN_ENABLE_RAILS)
} elseif {[info exists ::env(PDN_ENABLE_RAILS)]} {
    set enable_rails $::env(PDN_ENABLE_RAILS)
}

if { $enable_rails == 1 } {
    set rail_layer "Metal1"
    if {[info exists ::env(FP_PDN_RAIL_LAYER)]} {
        set rail_layer $::env(FP_PDN_RAIL_LAYER)
    } elseif {[info exists ::env(PDN_RAIL_LAYER)]} {
        set rail_layer $::env(PDN_RAIL_LAYER)
    }

    set rail_width 0.9
    if {[info exists ::env(FP_PDN_RAIL_WIDTH)]} {
        set rail_width $::env(FP_PDN_RAIL_WIDTH)
    } elseif {[info exists ::env(PDN_RAIL_WIDTH)]} {
        set rail_width $::env(PDN_RAIL_WIDTH)
    }

    add_pdn_stripe \
        -grid stdcell_grid \
        -layer $rail_layer \
        -width $rail_width \
        -followpins

    add_pdn_connect \
        -grid stdcell_grid \
        -layers "$rail_layer $v_layer"
}

define_pdn_grid \
    -macro \
    -default \
    -name macro_grid \
    -starts_with POWER \
    -halo "$h_halo $v_halo"

add_pdn_connect \
    -grid macro_grid \
    -layers "Metal2 $v_layer"