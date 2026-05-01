cmake_minimum_required(VERSION 3.16)

set(GENERATED_DIR "${CMAKE_CURRENT_BINARY_DIR}/generated")

idf_component_register(
    SRCS        "main.cpp"
    INCLUDE_DIRS "." "${GENERATED_DIR}"
    REQUIRES    esp-embeddedproto
)

# Generate C++ headers from .proto files.
# embeddedproto_generate() is provided by the esp-embeddedproto component.
# It produces a .h file for each .proto in OUT_DIR and makes OUT_DIR
# available as an include path on the target.
embeddedproto_generate(
    TARGET      ${COMPONENT_LIB}
    OUT_DIR     "${GENERATED_DIR}"
    PROTO_FILES "${CMAKE_CURRENT_SOURCE_DIR}/proto/hello.proto"
    PROTO_PATHS "${CMAKE_CURRENT_SOURCE_DIR}/proto"
)
