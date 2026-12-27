# Installs the latest Vulkan SDK on a GitHub Actions Windows runner, and makes
# it visible to the steps that follow. For CI only; on a developer's machine,
# install it from https://vulkan.lunarg.com/.
$ErrorActionPreference = 'Stop'

$ver = (Invoke-RestMethod "https://vulkan.lunarg.com/sdk/latest/windows.json").windows
echo "Vulkan SDK version: $ver"
curl.exe -o "$env:RUNNER_TEMP/VulkanSDK-Installer.exe" -L `
  "https://sdk.lunarg.com/sdk/download/$ver/windows/vulkan_sdk.exe"
& "$env:RUNNER_TEMP/VulkanSDK-Installer.exe" --accept-licenses `
  --default-answer --confirm-command install
Add-Content $env:GITHUB_ENV "VULKAN_SDK=C:\VulkanSDK\$ver"
Add-Content $env:GITHUB_PATH "C:\VulkanSDK\$ver\bin"
