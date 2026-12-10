set odb_list [glob -nocomplain runs/wokwi/*-odb-applydeftemplate/tt_um_pw32i.odb]
if {[llength $odb_list] == 0} {
    puts "No pre-GPL ODB found"
    exit 0
}
read_db [lindex $odb_list 0]

file mkdir gpl_frames
global_placement_debug -update 1 -pause 1000000 \
    -generate_images -images_path gpl_frames

global_placement -density 0.55 -routability_driven -timing_driven
exit
