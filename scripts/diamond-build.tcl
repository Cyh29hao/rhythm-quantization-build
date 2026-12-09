# Lattice Diamond 3.14 batch build for the exact QR50 project snapshot.
# PROJECT_ROOT is supplied by diamond-build.ps1.
if {![info exists ::env(PROJECT_ROOT)]} {
    puts stderr "PROJECT_ROOT environment variable is missing"
    exit 2
}
set project_root [file normalize $::env(PROJECT_ROOT)]
set build_dir [file join $project_root "build"]
set ldf [file join $build_dir "lab5.ldf"]
if {![file exists $ldf]} {
    puts stderr "Project file not found: $ldf"
    exit 2
}

cd $build_dir
puts "DIAMOND_BUILD_BEGIN"
puts "DIAMOND_PROJECT $ldf"
puts "DIAMOND_EXPECTED_DEVICE LCMXO2-4000HC-4MG132C"

if {[catch {prj_project open lab5.ldf} err]} {
    puts stderr "DIAMOND_OPEN_FAILED: $err"
    exit 2
}
if {[catch {prj_strgy set_value PROP_LST_EdfFrequency=12} err]} {
    puts stderr "DIAMOND_STRATEGY_FAILED: $err"
    exit 2
}
prj_project save

puts "DIAMOND_STAGE_SYNTHESIS_BEGIN"
if {[catch {prj_run Synthesis -impl impl1} err]} {
    puts stderr "DIAMOND_STAGE_SYNTHESIS_FAILED: $err"
    exit 2
}
puts "DIAMOND_STAGE_SYNTHESIS_DONE"

puts "DIAMOND_STAGE_TRANSLATE_BEGIN"
if {[catch {prj_run Translate -impl impl1} err]} {
    puts stderr "DIAMOND_STAGE_TRANSLATE_FAILED: $err"
    exit 2
}
puts "DIAMOND_STAGE_TRANSLATE_DONE"

puts "DIAMOND_STAGE_MAP_BEGIN"
if {[catch {prj_run Map -impl impl1} err]} {
    puts stderr "DIAMOND_STAGE_MAP_FAILED: $err"
    exit 2
}
puts "DIAMOND_STAGE_MAP_DONE"

puts "DIAMOND_STAGE_PAR_BEGIN"
if {[catch {prj_run PAR -impl impl1} err]} {
    puts stderr "DIAMOND_STAGE_PAR_FAILED: $err"
    exit 2
}
puts "DIAMOND_STAGE_PAR_DONE"

puts "DIAMOND_STAGE_PARTRACE_BEGIN"
if {[catch {prj_run PAR -impl impl1 -task PARTrace} err]} {
    puts stderr "DIAMOND_STAGE_PARTRACE_FAILED: $err"
    exit 2
}
puts "DIAMOND_STAGE_PARTRACE_DONE"

puts "DIAMOND_STAGE_JEDEC_BEGIN"
if {[catch {prj_run Export -impl impl1 -task Jedecgen} err]} {
    puts stderr "DIAMOND_STAGE_JEDEC_FAILED: $err"
    exit 2
}
puts "DIAMOND_STAGE_JEDEC_DONE"

prj_project close
puts "DIAMOND_BUILD_END"
exit 0
