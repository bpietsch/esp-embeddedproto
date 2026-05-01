# cmake/embeddedproto.cmake
#
# Provides embeddedproto_generate() — a CMake helper that invokes protoc with
# the EmbeddedProto plugin to generate .h headers from .proto sources.
#
# Prerequisites (run once before cmake):
#   pip install -e <component_dir>/EmbeddedProto/generator/
#
# Usage in a component's CMakeLists.txt:
#
#   idf_component_register(
#       SRCS "main.cpp"
#       INCLUDE_DIRS "." "${CMAKE_CURRENT_BINARY_DIR}/generated"
#       REQUIRES esp-embeddedproto
#   )
#
#   embeddedproto_generate(
#       TARGET      ${COMPONENT_LIB}
#       OUT_DIR     "${CMAKE_CURRENT_BINARY_DIR}/generated"
#       PROTO_FILES "${CMAKE_CURRENT_SOURCE_DIR}/proto/my_message.proto"
#       PROTO_PATHS "${CMAKE_CURRENT_SOURCE_DIR}/proto"
#   )
#
# Parameters:
#   TARGET      (required) CMake target that will consume the generated headers.
#   OUT_DIR     (required) Directory where .h files will be written.
#   PROTO_FILES (required) List of absolute paths to .proto input files.
#   PROTO_PATHS (optional) Additional -I search paths passed to protoc.
#
# The generated plugin binary (protoc-gen-eams) is located by:
#   1. EMBEDDEDPROTO_PLUGIN cmake/env variable (override)
#   2. protoc-gen-eams found on PATH (installed via pip)
#   3. A generated wrapper that invokes the bundled Python package directly

cmake_policy(PUSH)
cmake_policy(SET CMP0057 NEW)   # IN_LIST operator

# ---------------------------------------------------------------------------
# Internal: locate protoc
# ---------------------------------------------------------------------------
function(_embeddedproto_find_protoc)
    if(NOT PROTOC_EXECUTABLE)
        find_program(PROTOC_EXECUTABLE protoc
            HINTS "$ENV{HOME}/.local/bin" "/usr/local/bin" "/usr/bin"
        )
    endif()
    if(NOT PROTOC_EXECUTABLE)
        message(FATAL_ERROR
            "[esp-embeddedproto] protoc not found. Install it with:\n"
            "  macOS:  brew install protobuf\n"
            "  Ubuntu: sudo apt install -y protobuf-compiler\n"
        )
    endif()
    set(PROTOC_EXECUTABLE "${PROTOC_EXECUTABLE}" PARENT_SCOPE)
endfunction()

# ---------------------------------------------------------------------------
# Internal: locate/create the protoc-gen-eams plugin executable
# ---------------------------------------------------------------------------
function(_embeddedproto_find_plugin OUT_VAR)
    # 1. User-supplied override
    if(DEFINED EMBEDDEDPROTO_PLUGIN AND EXISTS "${EMBEDDEDPROTO_PLUGIN}")
        set(${OUT_VAR} "${EMBEDDEDPROTO_PLUGIN}" PARENT_SCOPE)
        return()
    endif()
    if(DEFINED ENV{EMBEDDEDPROTO_PLUGIN} AND EXISTS "$ENV{EMBEDDEDPROTO_PLUGIN}")
        set(${OUT_VAR} "$ENV{EMBEDDEDPROTO_PLUGIN}" PARENT_SCOPE)
        return()
    endif()

    # 2. Installed pip entry-point on PATH
    find_program(_EAMS_BIN protoc-gen-eams)
    if(_EAMS_BIN)
        set(${OUT_VAR} "${_EAMS_BIN}" PARENT_SCOPE)
        return()
    endif()

    # 3. Fall back: synthesise a wrapper that runs the bundled Python package.
    #    The package lives at EmbeddedProto/generator/ and its entry-point is
    #    EmbeddedProto.main:main_plugin (see pyproject.toml).
    #    The wrapper passes --protoc-plugin so main() dispatches to main_plugin().
    find_program(_PYTHON python3 python REQUIRED)

    set(_GEN_PKG_DIR "${EMBEDDEDPROTO_GENERATOR_DIR}")
    if(NOT EXISTS "${_GEN_PKG_DIR}/EmbeddedProto/main.py")
        message(FATAL_ERROR
            "[esp-embeddedproto] EmbeddedProto generator not found.\n"
            "Expected: ${_GEN_PKG_DIR}/EmbeddedProto/main.py\n"
            "Ensure the submodule is initialised:\n"
            "  git submodule update --init --recursive\n"
            "Then install the generator:\n"
            "  pip install -e ${_GEN_PKG_DIR}\n"
        )
    endif()

    # Check that the generated protobuf bindings exist (produced by setup.py / pip install)
    if(NOT EXISTS "${_GEN_PKG_DIR}/EmbeddedProto/embedded_proto_options_pb2.py")
        message(FATAL_ERROR
            "[esp-embeddedproto] embedded_proto_options_pb2.py not found.\n"
            "Install the generator package to build it:\n"
            "  pip install -e ${_GEN_PKG_DIR}\n"
            "Or run scripts/setup.sh.\n"
        )
    endif()

    set(_WRAPPER "${CMAKE_CURRENT_BINARY_DIR}/protoc-gen-eams")
    file(WRITE "${_WRAPPER}"
        "#!/bin/sh\nexec \"${_PYTHON}\" -c \"\nimport sys\nsys.path.insert(0, '${_GEN_PKG_DIR}')\nfrom EmbeddedProto.main import main_plugin\nmain_plugin()\n\"\n"
    )
    file(CHMOD "${_WRAPPER}"
        PERMISSIONS
            OWNER_READ OWNER_WRITE OWNER_EXECUTE
            GROUP_READ GROUP_EXECUTE
            WORLD_READ WORLD_EXECUTE
    )

    set(${OUT_VAR} "${_WRAPPER}" PARENT_SCOPE)
endfunction()

# ---------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------
function(embeddedproto_generate)
    cmake_parse_arguments(
        ARG
        ""
        "TARGET;OUT_DIR"
        "PROTO_FILES;PROTO_PATHS"
        ${ARGN}
    )

    if(NOT ARG_TARGET)
        message(FATAL_ERROR "[esp-embeddedproto] embeddedproto_generate: TARGET is required")
    endif()
    if(NOT ARG_OUT_DIR)
        message(FATAL_ERROR "[esp-embeddedproto] embeddedproto_generate: OUT_DIR is required")
    endif()
    if(NOT ARG_PROTO_FILES)
        message(FATAL_ERROR "[esp-embeddedproto] embeddedproto_generate: PROTO_FILES is required")
    endif()

    _embeddedproto_find_protoc()
    _embeddedproto_find_plugin(_PLUGIN)

    # ---- Build -I flag list ------------------------------------------------
    set(_PROTO_PATH_FLAGS "")

    # Always include the bundled options proto so protoc can resolve
    # "embedded_proto_options.proto" imports without user intervention.
    list(APPEND _PROTO_PATH_FLAGS "-I${EMBEDDEDPROTO_GENERATOR_DIR}")

    foreach(_path ${ARG_PROTO_PATHS})
        list(APPEND _PROTO_PATH_FLAGS "-I${_path}")
    endforeach()

    # Add the directory of each proto file itself
    foreach(_proto ${ARG_PROTO_FILES})
        get_filename_component(_proto_dir "${_proto}" DIRECTORY)
        set(_flag "-I${_proto_dir}")
        if(NOT "${_flag}" IN_LIST _PROTO_PATH_FLAGS)
            list(APPEND _PROTO_PATH_FLAGS "${_flag}")
        endif()
    endforeach()

    # ---- Generate custom commands ------------------------------------------
    file(MAKE_DIRECTORY "${ARG_OUT_DIR}")

    set(_generated_files "")

    foreach(_proto ${ARG_PROTO_FILES})
        get_filename_component(_proto_name "${_proto}" NAME_WE)
        # EmbeddedProto generator produces .h files (not .hpp)
        set(_output "${ARG_OUT_DIR}/${_proto_name}.h")

        add_custom_command(
            OUTPUT  "${_output}"
            COMMAND "${PROTOC_EXECUTABLE}"
                    "--plugin=protoc-gen-eams=${_PLUGIN}"
                    "--eams_out=${ARG_OUT_DIR}"
                    ${_PROTO_PATH_FLAGS}
                    "${_proto}"
            DEPENDS "${_proto}"
            COMMENT "[esp-embeddedproto] Generating ${_proto_name}.h from ${_proto}"
            VERBATIM
        )

        list(APPEND _generated_files "${_output}")
    endforeach()

    # ---- Wire the custom target into the build --------------------------------
    set(_gen_target "${ARG_TARGET}_embeddedproto_gen")
    add_custom_target("${_gen_target}" DEPENDS ${_generated_files})
    add_dependencies("${ARG_TARGET}" "${_gen_target}")

    # Expose the output directory as an include path on the consuming target
    target_include_directories("${ARG_TARGET}" PUBLIC "${ARG_OUT_DIR}")

    list(LENGTH ARG_PROTO_FILES _n)
    message(STATUS "[esp-embeddedproto] Registered ${_n} proto file(s) -> ${ARG_OUT_DIR}")
endfunction()

cmake_policy(POP)
