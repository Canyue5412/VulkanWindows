# VulkanWindows

![Platform](https://img.shields.io/badge/Platform-Windows%20x64-0078D6?logo=windows)
![API](https://img.shields.io/badge/Graphics-Vulkan%201.0%2B-AC162C?logo=vulkan)
![C++](https://img.shields.io/badge/C%2B%2B-17-00599C?logo=cplusplus)
![License](https://img.shields.io/badge/License-MIT-green)

[中文文档](#中文文档) | [English Documentation](#english-documentation)

---

<a id="中文文档"></a>

## 中文文档

**VulkanWindows** 是一个基于 Windows 平台、使用 **C++17** 与 **Vulkan API** 编写的实时 3D 模型渲染示例工程（参照并拓展自 Vulkan Tutorial 管线实践）。当前已实现完整的 3D OBJ 网格加载、SRGB 纹理贴图、GPU Mipmap 自动生成、硬件 MSAA 多重采样抗锯齿、深度测试与多帧并行渲染闭环，并预留了图形/计算统一队列族接口以便后续接入 Compute Shader。

### 渲染特性清单

- **Vulkan 核心初始化与调试**：Vulkan 1.0 实例创建、`VK_LAYER_KHRONOS_validation` 验证层（Debug 模式自动启用）、`VK_EXT_debug_utils` 回调与 GLFW Win32 Surface 集成。
- **设备与队列管理**：物理设备适用性检查（队列族、扩展、交换链与各向异性过滤支持），查询并获取统一的 `graphicsAndComputeFamily`（同时具备 `VK_QUEUE_GRAPHICS_BIT | VK_QUEUE_COMPUTE_BIT`）及呈现队列 `presentQueue`。
- **交换链与窗口自适应**：优先选择 `VK_FORMAT_B8G8R8A8_SRGB` 色彩格式与 `VK_PRESENT_MODE_MAILBOX_KHR`（回退 `FIFO`）；支持动态视口/裁剪（Dynamic Viewport & Scissor）、窗口缩放与最小化暂停恢复。
- **硬件 MSAA 与着色率采样**：自动探测 GPU 支持的最大颜色+深度采样数（`getMaxUsableSampleCount`），开启 Sample Rate Shading（`minSampleShading = 0.2f`）并通过 Render Pass Resolve Attachment 解析到交换链图像。
- **深度缓冲**：自动选择最优深度格式（`D32_SFLOAT` / `D32_SFLOAT_S8_UINT` / `D24_UNORM_S8_UINT`），启用 `VK_COMPARE_OP_LESS` 深度测试与写入。
- **3D 模型加载与索引去重**：通过 `tinyobjloader` 解析 Wavefront `.obj` 模型，利用 `std::unordered_map<Vertex, uint32_t>` 对顶点去重，通过暂存缓冲（Staging Buffer）上传至 `DEVICE_LOCAL` 顶点缓冲与索引缓冲。
- **纹理贴图与 GPU Mipmap**：通过 `stb_image` 加载 RGBA 纹理，利用 `vkCmdBlitImage` 在 GPU 端逐级生成完整 Mipmap 链，并配合最大硬件各向异性过滤（Anisotropic Filtering）采样器采样。
- **多帧并行渲染与 Uniform 缓冲**：`MAX_FRAMES_IN_FLIGHT = 2` 双帧并发，持久映射 Uniform Buffer 实时更新旋转的 MVP 变换矩阵，通过 `imageAvailableSemaphores`、按交换链图像索引隔离的 `renderFinishedSemaphores` 与 `inFlightFences` 实现 CPU/GPU 同步。

### 渲染管线流程图

```mermaid
flowchart TD
    subgraph Init["初始化阶段 (initVulkan)"]
        I1["Instance + Validation Layers + Surface"] --> I2["Physical & Logical Device (Graphics/Compute + Present)"]
        I2 --> I3["SwapChain + ImageViews + MSAA Color & Depth Resources"]
        I3 --> I4["RenderPass (Color MSAA + Depth + Resolve)"]
        I4 --> I5["DescriptorSetLayout + Graphics Pipeline (SPIR-V)"]
        I5 --> I6["Texture Upload + GPU Mipmaps + Sampler"]
        I6 --> I7["OBJ Model Load (tinyobjloader) + Staging -> DeviceLocal VB/IB"]
        I7 --> I8["Persistent UBOs + DescriptorSets + CommandBuffers + Sync"]
    end

    subgraph Frame["每帧渲染循环 (drawFrame)"]
        F1["Wait Fence & Acquire SwapChain Image"] --> F2["Update UBO (Model/View/Proj)"]
        F2 --> F3["Record CommandBuffer"]
        F3 --> P1["Vertex Input (pos, color, texCoord)"]
        P1 --> P2["Vertex Shader (binding 0: UBO)"]
        P2 --> P3["Rasterizer (Fill, Back-Face Cull, CCW) + MSAA"]
        P3 --> P4["Depth Test (LESS) + Fragment Shader (binding 1: texSampler)"]
        P4 --> P5["MSAA Color Attachment -> Resolve -> SwapChain Image"]
        P5 --> F4["vkQueueSubmit -> vkQueuePresentKHR"]
    end

    Init --> Frame
```

### 着色器输入输出与描述符绑定

| 阶段 / 资源 | 文件路径 | 绑定 / Location | 数据结构与说明 |
| :--- | :--- | :--- | :--- |
| **Vertex Input** | `vertex.h` | `location = 0, 1, 2` | `vec3 pos` (`R32G32B32_SFLOAT`), `vec3 color` (`R32G32B32_SFLOAT`), `vec2 texCoord` (`R32G32_SFLOAT`) |
| **Vertex Shader** | `shaders/shader.vert/shader.vert` | `binding = 0` (`UBO`) | 输入 `UniformBufferObject { mat4 model; mat4 view; mat4 proj; }`，输出 `gl_Position`, `fragColor`, `fragTexCoord` |
| **Fragment Shader** | `shaders/shader.frag/shader.frag` | `binding = 1` (`sampler2D`) | 采样 `texSampler(fragTexCoord)` 输出 `outColor`（`fragColor` 当前未参与混合） |

### 项目目录结构

```text
VulkanWindows/
├── main.cpp                         # 程序入口，启动 VulkanApplication
├── VulkanApplication.h / .cpp       # Vulkan 生命周期、资源管理与渲染循环主体
├── vertex.h                         # Vertex 定义、管线顶点描述与 std::hash 特化
├── UniformBufferObject.h            # MVP 矩阵 UBO（alignas(16) 对齐）
├── CMakeLists.txt                   # CMake 构建配置（自动集成 Vulkan::glslc 与 vcpkg 依赖）
├── vcpkg.json                       # vcpkg Manifest 模式依赖清单（glfw3/glm/stb/tinyobjloader）
├── VulkanWindows.slnx               # Visual Studio 解决方案文件
├── VulkanWindows.vcxproj            # Visual Studio 工程配置（引用 VULKAN_SDK 与 VCPKG_ROOT）
├── VulkanWindows.vcxproj.filters    # VS 解决方案资源管理器分组
├── VulkanWindows.rc / resource.h    # Windows 资源脚本
├── shaders/
│   ├── shader.vert/shader.vert      # GLSL 450 顶点着色器源码
│   ├── shader.frag/shader.frag      # GLSL 450 片元着色器源码
│   ├── vert.spv / frag.spv          # 预编译 SPIR-V 二进制
│   └── compile.bat                  # 基于 VULKAN_SDK/PATH 的着色器编译脚本
├── textures/
│   ├── viking_room.png              # Viking Room 漫反射贴图（当前使用）
│   └── texture.jpg                  # 早期测试贴图
└── models/                          # 运行期模型目录（需放置 viking_room.obj，详见下文）
```

### 依赖与环境配置

| 依赖项 | 用途 | 推荐版本 / 安装方式 |
| :--- | :--- | :--- |
| **Visual Studio** | MSVC 编译器与 MSBuild（工程默认工具集 `v145`，可在属性页重定向至 `v143` / VS 2022） | Visual Studio 2022 / 2026（含“使用 C++ 的桌面开发”） |
| **Vulkan SDK** | `vulkan/vulkan.h`、`vulkan-1.lib`、验证层与 `glslc` 编译器 | [LunarG Vulkan SDK](https://vulkan.lunarg.com/) 1.3 / 1.4+（安装后自动设置 `VULKAN_SDK` 环境变量） |
| **GLFW** | 跨平台窗口与 Vulkan Surface 集成 | `vcpkg install glfw3:x64-windows` |
| **GLM** | 向量、矩阵与透视变换数学库 | `vcpkg install glm:x64-windows` |
| **stb** | `stb_image.h` 纹理图像解码 | `vcpkg install stb:x64-windows` |
| **tinyobjloader** | `tiny_obj_loader.h` Wavefront `.obj` 模型解析 | `vcpkg install tinyobjloader:x64-windows` |

#### 快速安装第三方依赖（vcpkg）

```powershell
# 1. 确保环境变量 VULKAN_SDK 与 VCPKG_ROOT 已正确配置
# 2. 安装 x64 依赖库
vcpkg install glfw3 glm stb tinyobjloader --triplet x64-windows
```

> **模型资源说明**：程序启动时默认加载 `models/viking_room.obj` 与 `textures/viking_room.png`。由于历史 `.gitignore` 的 `*.obj` 规则，`models/viking_room.obj` 未随仓库提交（现已通过 `!models/**/*.obj` 放行）。运行前请将 [Vulkan Tutorial - Viking Room](https://vulkan-tutorial.com/Loading_models) 的 `viking_room.obj` 放置于项目根目录下的 `models/viking_room.obj`。

### 编译与运行

#### 方式一：CMake + vcpkg Manifest 模式（推荐，零手工路径配置）

无需全局安装依赖，借助 Visual Studio 自带或独立安装的 `vcpkg` 工具链即可自动拉取并隔离构建 `glfw3` / `glm` / `stb` / `tinyobjloader`，并自动调用 `Vulkan::glslc` 编译着色器：

```powershell
# 配置（以 Visual Studio 2026 自带 vcpkg 工具链为例，VS 2022 可改为 "Visual Studio 17 2022" 与对应路径）
cmake -S . -B build -G "Visual Studio 18 2026" -A x64 `
  -DCMAKE_TOOLCHAIN_FILE="<VS_INSTALL_DIR>/VC/vcpkg/scripts/buildsystems/vcpkg.cmake"

# 编译 Debug / Release
cmake --build build --config Debug --target VulkanWindows
cmake --build build --config Release --target VulkanWindows
```

#### 方式二：Visual Studio 工程（`.slnx` / `.vcxproj`）

1. 使用 Visual Studio 打开 `VulkanWindows.slnx`（或 `VulkanWindows.vcxproj`）。
2. 将顶部配置切换为 **`Debug | x64`** 或 **`Release | x64`**（当前仅 `x64` 配置了 Vulkan 与第三方库路径）。
3. 如本机安装的是 Visual Studio 2022，右键项目 -> **重定目标项目**，将平台工具集由 `v145` 调整为 `v143`。
4. 确认项目属性 -> **调试** -> **工作目录** 为 `$(ProjectDir)`，以便正确解析 `shaders/*.spv`、`models/viking_room.obj` 与 `textures/viking_room.png`。
5. 确保 `glfw3.dll`（位于 `%VCPKG_ROOT%\installed\x64-windows\bin` 或 `debug\bin`）在系统 `PATH` 中，或已复制到生成目录 `x64\Debug` / `x64\Release`。
6. 按 `F5` 构建并运行，或使用命令行编译：

```powershell
msbuild VulkanWindows.vcxproj /p:Configuration=Debug /p:Platform=x64 /m
```

### 着色器编译命令

当修改 `shaders/shader.vert/shader.vert` 或 `shaders/shader.frag/shader.frag` 后，可直接运行批处理脚本重新生成 SPIR-V：

```powershell
.\shaders\compile.bat
```

或手动调用 `glslc`：

```powershell
& "$env:VULKAN_SDK\Bin\glslc.exe" shaders/shader.vert/shader.vert -o shaders/vert.spv
& "$env:VULKAN_SDK\Bin\glslc.exe" shaders/shader.frag/shader.frag -o shaders/frag.spv
```

### 工程进展与未来模块化重构建议

#### 1. 已完成的 Phase 1 工程修复与验证
- **修复交换链重建同步对象泄漏**：拆分 `createRenderFinishedSemaphores()`，`recreateSwapChain()` 仅重建按交换链图像数量分配的 `renderFinishedSemaphores`，并在 `cleanupSwapChain()` 中安全释放与置空句柄。
- **修复纹理加载边界与溢出隐患**：在 `createTextureImage()` 中提前执行 `if (!pixels)` 与 `texWidth <= 0 || texHeight <= 0` 校验，并将 `imageSize` 转为 64 位 `VkDeviceSize`。
- **修正缓冲用途标志**：修复 `createVertexBuffer()` staging buffer 误传 `VK_BUFFER_USAGE_VERTEX_BUFFER_BIT`，移除 `createBuffer()` 对所有缓冲强制追加 `VK_BUFFER_USAGE_TRANSFER_SRC_BIT`。
- **对齐物理设备特性检查**：在 `isDeviceSuitable()` 中补充 `supportedFeatures.sampleRateShading` 校验，与 `createLogicalDevice()` 启用项一致。
- **解除头文件循环依赖与边界加固**：使 `vertex.h` / `UniformBufferObject.h` 自包含并统一 `GLM_FORCE_DEPTH_ZERO_TO_ONE` 守卫；在 `loadModel()` 中增加 `texcoord_index` 上下界校验；引入 `CMakeLists.txt` + `vcpkg.json`（Manifest Mode），并在本机 `Vulkan SDK 1.4.370.0` + `VS 2026` 下完成 `Debug | x64` 与 `Release | x64` 零告警编译验证。

#### 2. Phase 2 模块化重构与特性演进建议
- **拆分单体 `VulkanApplication`**（约 1,720 行）为职责清晰的独立组件：
  - `VulkanContext`：Instance、Validation Messenger、Surface、Physical/Logical Device、Queue 管理
  - `SwapChainManager`：SwapChain、ImageViews、MSAA Color / Depth 附件、Framebuffers 与窗口重建
  - `BufferUtils` / `ImageUtils`：通用 Buffer/Image 分配、单次命令提交、布局转换与 Mipmap 生成
  - `PipelineBuilder`：ShaderModule、RenderPass、DescriptorSetLayout 与 Graphics/Compute Pipeline 构建
  - `AssetLoader`：`tinyobjloader` 网格解析、`stb_image` 纹理加载与多材质支持
  - `Renderer`：帧同步、CommandBuffer 录制、UBO 更新与 `drawFrame` 调度
- **补全 Compute Shader 管线**：完成 `7c3c3f3` 预留的 `computeQueue` 路径（如粒子系统或后处理计算着色器）。

---

<a id="english-documentation"></a>

## English Documentation

**VulkanWindows** is a Windows **C++17** / **Vulkan** real-time 3D model rendering project inspired by and extended from the Vulkan Tutorial pipeline. It implements Wavefront `.obj` mesh loading, sRGB texture sampling, GPU-side mipmap generation, hardware MSAA with sample-rate shading, depth buffering, and multi-frame-in-flight rendering, while preparing a unified Graphics + Compute queue family for future Compute Shader integration.

### Rendering Features

- **Core Vulkan Setup & Debugging**: Vulkan 1.0 instance creation, `VK_LAYER_KHRONOS_validation` (enabled automatically in Debug builds), `VK_EXT_debug_utils` messenger, and GLFW Win32 surface integration.
- **Device & Queue Management**: Physical device suitability checks (queue families, extensions, swapchain support, anisotropic filtering), selecting a unified `graphicsAndComputeFamily` (`VK_QUEUE_GRAPHICS_BIT | VK_QUEUE_COMPUTE_BIT`) alongside `presentQueue`.
- **Swapchain & Resize Handling**: Prefers `VK_FORMAT_B8G8R8A8_SRGB` and `VK_PRESENT_MODE_MAILBOX_KHR` (fallback `FIFO`), with dynamic viewport/scissor state and graceful swapchain recreation on window resize or minimization.
- **Hardware MSAA & Sample Rate Shading**: Queries maximum usable color+depth MSAA samples (`getMaxUsableSampleCount`), enables sample shading (`minSampleShading = 0.2f`), and resolves to the swapchain image via a Render Pass resolve attachment.
- **Depth Buffering**: Picks the best supported depth format (`D32_SFLOAT` / `D32_SFLOAT_S8_UINT` / `D24_UNORM_S8_UINT`) with `VK_COMPARE_OP_LESS` depth testing.
- **3D Model Loading & Vertex Deduplication**: Loads `.obj` geometry with `tinyobjloader`, deduplicates vertices via `std::unordered_map<Vertex, uint32_t>`, and uploads vertex/index data to `DEVICE_LOCAL` memory using staging buffers.
- **Textures & GPU Mipmaps**: Decodes RGBA textures with `stb_image`, generates full mipmap chains on the GPU via `vkCmdBlitImage`, and samples with hardware anisotropic filtering.
- **Frames in Flight & Sync**: Double-buffered frames (`MAX_FRAMES_IN_FLIGHT = 2`) with persistently mapped MVP uniform buffers, `imageAvailableSemaphores`, per-swapchain-image `renderFinishedSemaphores`, and `inFlightFences`.

### Pipeline Architecture

```mermaid
flowchart TD
    subgraph Init["Initialization (initVulkan)"]
        I1["Instance + Validation Layers + Surface"] --> I2["Physical & Logical Device (Graphics/Compute + Present)"]
        I2 --> I3["SwapChain + ImageViews + MSAA Color & Depth Resources"]
        I3 --> I4["RenderPass (Color MSAA + Depth + Resolve)"]
        I4 --> I5["DescriptorSetLayout + Graphics Pipeline (SPIR-V)"]
        I5 --> I6["Texture Upload + GPU Mipmaps + Sampler"]
        I6 --> I7["OBJ Model Load (tinyobjloader) + Staging -> DeviceLocal VB/IB"]
        I7 --> I8["Persistent UBOs + DescriptorSets + CommandBuffers + Sync"]
    end

    subgraph Frame["Per-Frame Loop (drawFrame)"]
        F1["Wait Fence & Acquire SwapChain Image"] --> F2["Update UBO (Model/View/Proj)"]
        F2 --> F3["Record CommandBuffer"]
        F3 --> P1["Vertex Input (pos, color, texCoord)"]
        P1 --> P2["Vertex Shader (binding 0: UBO)"]
        P2 --> P3["Rasterizer (Fill, Back-Face Cull, CCW) + MSAA"]
        P3 --> P4["Depth Test (LESS) + Fragment Shader (binding 1: texSampler)"]
        P4 --> P5["MSAA Color Attachment -> Resolve -> SwapChain Image"]
        P5 --> F4["vkQueueSubmit -> vkQueuePresentKHR"]
    end

    Init --> Frame
```

### Shader Interface & Bindings

| Stage / Resource | Source Path | Binding / Location | Description |
| :--- | :--- | :--- | :--- |
| **Vertex Input** | `vertex.h` | `location = 0, 1, 2` | `vec3 pos`, `vec3 color`, `vec2 texCoord` |
| **Vertex Shader** | `shaders/shader.vert/shader.vert` | `binding = 0` (`UBO`) | Reads `UniformBufferObject { mat4 model; mat4 view; mat4 proj; }`, outputs `gl_Position`, `fragColor`, `fragTexCoord` |
| **Fragment Shader** | `shaders/shader.frag/shader.frag` | `binding = 1` (`sampler2D`) | Samples `texSampler(fragTexCoord)` to `outColor` |

### Prerequisites & Setup

1. **Visual Studio** (VS 2026 / toolset `v145`, or retarget to VS 2022 / `v143`) with the **Desktop development with C++** workload.
2. **Vulkan SDK** (1.3 / 1.4+) installed with the `VULKAN_SDK` environment variable configured.
3. **vcpkg** with `VCPKG_ROOT` set and x64 packages installed:

```powershell
vcpkg install glfw3 glm stb tinyobjloader --triplet x64-windows
```

4. **3D Model Asset**: Place `viking_room.obj` (from the [Vulkan Tutorial Loading Models](https://vulkan-tutorial.com/Loading_models) chapter) at `models/viking_room.obj` (paired with the existing `textures/viking_room.png`).

### Build & Run

#### Option 1: CMake + vcpkg Manifest Mode (Recommended)

Dependencies (`glfw3`, `glm`, `stb`, `tinyobjloader`) are installed automatically in isolated manifest mode via `vcpkg.json`, and shaders are compiled automatically via `Vulkan::glslc`:

```powershell
cmake -S . -B build -G "Visual Studio 18 2026" -A x64 `
  -DCMAKE_TOOLCHAIN_FILE="<VS_INSTALL_DIR>/VC/vcpkg/scripts/buildsystems/vcpkg.cmake"

cmake --build build --config Debug --target VulkanWindows
cmake --build build --config Release --target VulkanWindows
```

#### Option 2: Visual Studio Project (`.slnx` / `.vcxproj`)

1. Open `VulkanWindows.slnx` (or `VulkanWindows.vcxproj`) in Visual Studio.
2. Select **`Debug | x64`** or **`Release | x64`**.
3. Ensure the Debugging Working Directory is `$(ProjectDir)` and `glfw3.dll` is available in `PATH` or the output directory.
4. Build and run (`F5`), or build from a Developer PowerShell prompt:

```powershell
msbuild VulkanWindows.vcxproj /p:Configuration=Debug /p:Platform=x64 /m
```

### Shader Compilation

Run the portable compile script (uses `%VULKAN_SDK%\Bin\glslc.exe` or `glslc` from `PATH`):

```powershell
.\shaders\compile.bat
```

Or invoke `glslc` directly:

```powershell
& "$env:VULKAN_SDK\Bin\glslc.exe" shaders/shader.vert/shader.vert -o shaders/vert.spv
& "$env:VULKAN_SDK\Bin\glslc.exe" shaders/shader.frag/shader.frag -o shaders/frag.spv
```

### Progress & Refactoring Roadmap

- **Completed in Phase 1 (Build-Verified on VS 2026 + Vulkan SDK 1.4.370)**:
  - Fixed swapchain recreation sync leak by splitting `createRenderFinishedSemaphores()` and resetting destroyed swapchain handles in `cleanupSwapChain()`.
  - Fixed `createTextureImage()` null-check ordering, added positive dimension bounds checks, and widened `imageSize` calculation to `VkDeviceSize`.
  - Fixed `createVertexBuffer()` staging buffer usage flag and removed unconditional `VK_BUFFER_USAGE_TRANSFER_SRC_BIT` OR-ing in `createBuffer()`.
  - Added `supportedFeatures.sampleRateShading` check in `isDeviceSuitable()` to match `createLogicalDevice()`.
  - Broke circular includes in `vertex.h` / `UniformBufferObject.h`, guarded `GLM_FORCE_DEPTH_ZERO_TO_ONE`, bounded `texcoord_index` in `loadModel()`, and added `CMakeLists.txt` + `vcpkg.json` manifest support.
- **Planned in Phase 2**:
  - Split the monolithic ~1,720-line `VulkanApplication.cpp` into `VulkanContext`, `SwapChainManager`, `BufferUtils`/`ImageUtils`, `PipelineBuilder`, `AssetLoader`, and `Renderer`.
  - Complete the WIP Compute Shader pipeline using the already-queried `computeQueue`.

---

## License

This project is licensed under the [MIT License](LICENSE).
