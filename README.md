# esp-embeddedproto

An ESP-IDF component that wraps [EmbeddedProto](https://github.com/Embedded-AMS/EmbeddedProto) — a C++ Protocol Buffers implementation for resource-constrained embedded systems — and integrates the EmbeddedProto `protoc` code-generation plugin into the CMake build.

## Features

- EmbeddedProto C++ library (with sources) surfaced as an ESP-IDF component
- `embeddedproto_generate()` CMake function to auto-generate `.h` headers from `.proto` files at build time
- `scripts/generate.py` standalone helper for manual / CI generation
- `scripts/setup.sh` one-shot setup (submodule init + Python package install)

## Requirements

| Tool | Version |
|------|---------|
| ESP-IDF | >= 5.0 |
| protoc | any recent release |
| Python | >= 3.10 |

> **protobuf version note:** EmbeddedProto's generator package declares `protobuf<7` in its
> `pyproject.toml`, but `setup.py` generates `embedded_proto_options_pb2.py` using the system
> `protoc`.  If your system `protoc` is version 28+ (libprotoc 28.x → Python protobuf 5.x /
> libprotoc 34.x → Python protobuf 7.x), you must install a matching Python protobuf package:
> ```sh
> pip install "protobuf>=7"   # for protoc 34.x / libprotoc 7.x
> ```

Install `protoc`:

```bash
# macOS
brew install protobuf

# Debian / Ubuntu
sudo apt install -y protobuf-compiler
```

## Getting started

### 1. Add as a submodule to your project

```bash
git submodule add https://github.com/your-org/esp-embeddedproto.git components/esp-embeddedproto
cd components/esp-embeddedproto
git submodule update --init --recursive   # initialises EmbeddedProto
```

### 2. Install the generator and its dependencies

```bash
bash components/esp-embeddedproto/scripts/setup.sh
```

This installs the `EmbeddedProto` Python package (and the `protoc-gen-eams` entry-point) into your active Python environment.

### 3. Reference the component in your main component

```cmake
# <project>/main/CMakeLists.txt

set(GENERATED_DIR "${CMAKE_CURRENT_BINARY_DIR}/generated")

idf_component_register(
    SRCS        "app_main.cpp"
    INCLUDE_DIRS "." "${GENERATED_DIR}"
    REQUIRES    esp-embeddedproto
)

embeddedproto_generate(
    TARGET      ${COMPONENT_LIB}
    OUT_DIR     "${GENERATED_DIR}"
    PROTO_FILES "${CMAKE_CURRENT_SOURCE_DIR}/proto/my_message.proto"
    PROTO_PATHS "${CMAKE_CURRENT_SOURCE_DIR}/proto"
)
```

### 4. Build

```bash
idf.py build
```

The `.h` headers are generated during the CMake configure step and placed in `${GENERATED_DIR}`.

## `embeddedproto_generate()` reference

```cmake
embeddedproto_generate(
    TARGET      <target>            # CMake target consuming the headers (required)
    OUT_DIR     <directory>         # Where to write .h files (required)
    PROTO_FILES <file> [<file>…]   # Absolute paths to .proto inputs (required)
    PROTO_PATHS <dir>  [<dir>…]    # Extra -I search paths (optional)
)
```

The function:

1. Locates `protoc` on `PATH`.
2. Locates the `protoc-gen-eams` plugin (installed entry-point, then falls back to a generated wrapper around the bundled package).
3. Always adds `EmbeddedProto/generator/` to the protoc include path so that `embedded_proto_options.proto` imports resolve without user intervention.
4. Creates one `add_custom_command` per proto file that produces a `.h` in `OUT_DIR`.
5. Adds `OUT_DIR` to the target's include paths.

Override the plugin binary by setting `EMBEDDEDPROTO_PLUGIN` (CMake variable or environment variable).

## Using generated classes

EmbeddedProto uses C++ templates to avoid heap allocation.  Every `string` or `bytes` field adds a template parameter that caps the field's maximum byte length.

```cpp
#include <WriteBufferFixedSize.h>
#include <ReadBufferFixedSize.h>
#include "my_message.h"   // generated

// Instantiate with max 64 bytes for the 'name' string field
mypackage::MyMessage<64> msg;

// Set fields
msg.mutable_name().set("hello", 5);  // set(const char* data, uint32_t length)
msg.set_count(7);

// Serialize
EmbeddedProto::WriteBufferFixedSize<256> write_buf;
msg.serialize(write_buf);
// wire bytes: write_buf.get_data(), write_buf.get_size()

// Deserialize
EmbeddedProto::ReadBufferFixedSize<256> read_buf;
memcpy(read_buf.get_data(), write_buf.get_data(), write_buf.get_size());
read_buf.set_bytes_written(write_buf.get_size());

mypackage::MyMessage<64> received;
received.deserialize(read_buf);
```

## Standalone code generation

```bash
# Generate from one or more proto files
python3 scripts/generate.py \
    --proto-path proto/ \
    --out-dir src/generated \
    proto/my_message.proto

# With verbose output showing the protoc invocation
python3 scripts/generate.py -v proto/my_message.proto
```

Run `python3 scripts/generate.py --help` for full options.

## Example

See [`example/`](example/) for a complete ESP-IDF project that serialises and deserialises a `Greeting` message.

```bash
cd example
idf.py set-target esp32
idf.py build
idf.py flash monitor
```

## Directory structure

```
esp-embeddedproto/
├── CMakeLists.txt          # ESP-IDF component registration
├── idf_component.yml       # IDF Component Manager manifest
├── .gitmodules             # EmbeddedProto submodule declaration
├── EmbeddedProto/          # git submodule — Embedded-AMS/EmbeddedProto
│   ├── src/                #   C++ library headers and sources
│   └── generator/          #   Python protoc plugin package
├── cmake/
│   └── embeddedproto.cmake # embeddedproto_generate() CMake function
├── scripts/
│   ├── setup.sh            # One-shot setup helper
│   └── generate.py         # Standalone code-generation script
└── example/
    ├── CMakeLists.txt
    └── main/
        ├── CMakeLists.txt
        ├── main.cpp
        └── proto/
            └── hello.proto
```

## License

This wrapper component is released under the MIT License.
EmbeddedProto is licensed under the [GNU GPL v3 (open source) or a commercial license](https://EmbeddedProto.com/license/).
