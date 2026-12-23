# Adds tests from LICHII_PROBES (absolute paths) to a plain Toffee checkout without changing its files.
# Toffee includes this through CMAKE_PROJECT_toffee_INCLUDE, before its own targets exist, so adding
# them waits until the end of its CMakeLists.txt.
function(lichii_add_probes)
    foreach(source IN LISTS LICHII_PROBES)
        get_filename_component(name "${source}" NAME_WE)
        add_executable(probe_${name} EXCLUDE_FROM_ALL "${source}")
        target_link_options(probe_${name} PRIVATE -static)
        target_link_libraries(probe_${name} PRIVATE toffee_core)
        set_target_properties(probe_${name} PROPERTIES AUTOMOC OFF AUTOUIC OFF AUTORCC OFF
                              RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/probes")
    endforeach()
endfunction()
cmake_language(DEFER CALL lichii_add_probes)
