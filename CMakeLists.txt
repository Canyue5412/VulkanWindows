cmake_minimum_required(VERSION 3.20)
project(VulkanWindows LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

find_package(Vulkan REQUIRED)
find_package(glfw3 CONFIG REQUIRED)
find_package(glm CONFIG REQUIRED)
find_path(Stb_INCLUDE_DIR "stb_image.h" PATH_SUFFIXES stb REQUIRED)
# VulkanApplication.cpp provides the tinyobjloader implementation.
find_path(TINYOBJLOADER_INCLUDE_DIR "tiny_obj_loader.h" REQUIRED)

add_executable(VulkanWindows
    main.cpp
    VulkanApplication.cpp
    VulkanApplication.h
    vertex.h
    UniformBufferObject.h
)
target_compile_definitions(VulkanWindows PRIVATE GLM_FORCE_DEPTH_ZERO_TO_ONE NOMINMAX)
if(MSVC)
    target_compile_options(VulkanWindows PRIVATE /utf-8)
endif()
target_include_directories(VulkanWindows PRIVATE ${Stb_INCLUDE_DIR} ${TINYOBJLOADER_INCLUDE_DIR})
target_link_libraries(VulkanWindows PRIVATE Vulkan::Vulkan glfw glm::glm)
set_target_properties(VulkanWindows PROPERTIES VS_DEBUGGER_WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}")

if(TARGET Vulkan::glslc)
    set_property(DIRECTORY PROPERTY CLEAN_NO_CUSTOM TRUE)
    set(shader_outputs "")
    foreach(stage IN ITEMS vert frag)
        set(shader "${CMAKE_CURRENT_SOURCE_DIR}/shaders/shader.${stage}/shader.${stage}")
        set(output "${CMAKE_CURRENT_SOURCE_DIR}/shaders/${stage}.spv")
        add_custom_command(
            OUTPUT "${output}"
            COMMAND Vulkan::glslc "${shader}" -o "${output}"
            DEPENDS "${shader}"
            VERBATIM
        )
        list(APPEND shader_outputs "${output}")
    endforeach()
    add_custom_target(VulkanShaders DEPENDS ${shader_outputs})
    add_dependencies(VulkanWindows VulkanShaders)
else()
    message(WARNING "Vulkan::glslc not found; skipping shader compilation (relying on prebuilt shaders/*.spv).")
endif()
