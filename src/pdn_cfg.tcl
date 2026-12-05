source $::env(SCRIPTS_DIR)/openroad/common/set_global_connections.tcl
set_global_connections

define_pdn_grid \
    -name stdcell_grid \
    -starts_with POWER \
    -voltage_domain CORE \
    -pins Metal4

add_pdn_stripe \
    -grid stdcell_grid \
    -layer Metal4 \
    -width 1.6 \
    -pitch 38.87 \
    -offset 2.0 \
    -starts_with POWER

add_pdn_stripe \
    -grid stdcell_grid \
    -layer Metal1 \
    -width 0.9 \
    -followpins

add_pdn_connect \
    -grid stdcell_grid \
    -layers "Metal1 Metal4"

define_pdn_grid \
    -macro \
    -default \
    -name macro_grid \
    -starts_with POWER \
    -halo "2.0 10.0"

add_pdn_connect \
    -grid macro_grid \
    -layers "Metal2 Metal3"

add_pdn_connect \
    -grid macro_grid \
    -layers "Metal3 Metal4"