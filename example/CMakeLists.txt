cmake_minimum_required(VERSION 3.16)

# Make the parent directory (the component itself) available as a component
set(EXTRA_COMPONENT_DIRS "${CMAKE_CURRENT_LIST_DIR}/..")

include($ENV{IDF_PATH}/tools/cmake/project.cmake)
project(embeddedproto_example)
