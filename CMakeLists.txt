cmake_minimum_required(VERSION 3.16)

set(EMBEDDEDPROTO_COMPONENT_DIR "${CMAKE_CURRENT_LIST_DIR}")
set(EMBEDDEDPROTO_DIR "${EMBEDDEDPROTO_COMPONENT_DIR}/EmbeddedProto")

if(NOT EXISTS "${EMBEDDEDPROTO_DIR}/src")
    message(FATAL_ERROR
        "\n[esp-embeddedproto] EmbeddedProto submodule not initialized.\n"
        "Run: git submodule update --init --recursive\n"
        "Or:  bash ${EMBEDDEDPROTO_COMPONENT_DIR}/scripts/setup.sh\n"
    )
endif()

# EmbeddedProto is largely header-only; pick up any .cpp files if present
file(GLOB EMBEDDEDPROTO_SRCS "${EMBEDDEDPROTO_DIR}/src/*.cpp")

idf_component_register(
    SRCS            ${EMBEDDEDPROTO_SRCS}
    INCLUDE_DIRS    "${EMBEDDEDPROTO_DIR}/src"
)

# Require at least C++11
target_compile_features(${COMPONENT_LIB} PUBLIC cxx_std_11)

# Expose the generator directory path as a cache variable so downstream
# CMakeLists files can reference it directly if needed.
set(EMBEDDEDPROTO_GENERATOR_DIR
    "${EMBEDDEDPROTO_DIR}/generator"
    CACHE INTERNAL "Path to the EmbeddedProto protoc plugin directory"
)

# Load the code-generation helper functions
include("${EMBEDDEDPROTO_COMPONENT_DIR}/cmake/embeddedproto.cmake")
