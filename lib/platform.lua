-- The platform a hook works for, and the php-bin archive suffix that serves it.
--
-- RUNTIME describes the machine mise runs on, except while mise writes a
-- lockfile entry: then mise calls PreInstall with RUNTIME.osType and
-- RUNTIME.archType set to that entry's platform, this machine's included, and
-- RUNTIME.envType set to nil. mise loads this file before that, so HOST below
-- always names this machine. On a Linux host mise sets envType to "gnu" or
-- "musl", from its libc setting (MISE_LIBC) or its own detection, so a nil
-- envType on Linux means a lockfile entry, which may be for another machine,
-- and the host checks below never run for it.

local M = {}

local OS_NAMES = {
    darwin = "macos",
    macos = "macos",
    linux = "linux",
}

local ARCH_NAMES = {
    arm64 = "aarch64",
    aarch64 = "aarch64",
    amd64 = "x86_64",
    x86_64 = "x86_64",
    x64 = "x86_64",
}

-- Platforms php-bin publishes, keyed by "<os>-<arch>" with the names above.
local TARGETS = {
    ["macos-aarch64"] = { suffix = "macos-aarch64", label = "macOS arm64" },
    ["linux-x86_64"] = { suffix = "linux-x86_64", label = "Linux x86_64" },
    ["linux-aarch64"] = { suffix = "linux-aarch64", label = "Linux aarch64" },
}

local SUPPORTED = "macOS arm64, Linux x86_64, and Linux aarch64 with glibc"

local function file_exists(path)
    local handle = io.open(path, "r")
    if handle == nil then
        return false
    end

    handle:close()
    return true
end

-- True when root holds the NixOS marker file or an os-release naming NixOS.
local function names_nixos(root)
    if file_exists(root .. "/etc/NIXOS") then
        return true
    end

    local handle = io.open(root .. "/etc/os-release", "r")
    if handle == nil then
        return false
    end

    local content = handle:read("*a") or ""
    handle:close()
    for line in content:gmatch("[^\r\n]+") do
        local id = line:match("^ID=[\"']?([%w._-]+)[\"']?%s*$")
        if id ~= nil then
            return id == "nixos"
        end
    end

    return false
end

-- True on NixOS, which keeps no dynamic loader at /lib64 or /lib, so a
-- glibc binary built for other distributions cannot start there.
--
-- scripts/test.sh sets MISE_PHP_TEST_ROOT to a directory holding a fake /etc.
-- It is read in addition to the real /etc, never instead, so it can only add
-- a refusal and cannot let NixOS through.
local function is_nixos()
    if names_nixos("") then
        return true
    end

    local test_root = os.getenv("MISE_PHP_TEST_ROOT")
    return test_root ~= nil and test_root ~= "" and names_nixos(test_root)
end

-- Refuse a Linux host the published binaries cannot run on.
local function assert_host_runs_glibc_binaries()
    local env_type = RUNTIME.envType
    if env_type == nil then
        return
    end

    if env_type == "musl" then
        error("php binaries need glibc 2.17 or newer; this Linux system uses musl libc"
            .. " (for example Alpine Linux), which is not supported. Supported targets: " .. SUPPORTED)
    end

    if is_nixos() then
        error("php binaries are built for Linux distributions with a standard glibc loader;"
            .. " NixOS is not supported. Supported targets: " .. SUPPORTED)
    end
end

-- The platform RUNTIME names now, as "<os>-<arch>" with the names above. A name
-- the tables do not list stays as it is, so two unsupported platforms differ.
local function runtime_platform()
    local os_type = tostring(RUNTIME.osType)
    local arch_type = tostring(RUNTIME.archType)
    return (OS_NAMES[os_type] or os_type) .. "-" .. (ARCH_NAMES[arch_type] or arch_type)
end

-- The machine mise runs on, read once while this file loads.
local HOST = runtime_platform()

-- The platform this hook works for: { suffix, label }. Raises an
-- unsupported-target error for any other operating system or architecture,
-- and for a Linux host whose libc the binaries cannot use.
--
-- Returns nil instead for a platform php-bin does not build, such as Intel
-- macOS or Windows, when it is not this machine. mise writes lockfile entries
-- for those by default, and a plugin error would abort the whole lockfile, so
-- PreInstall returns no archive for them and mise leaves them out.
function M.current()
    local name = runtime_platform()
    local target = TARGETS[name]

    if target == nil then
        if name ~= HOST then
            return nil
        end
        error("php binaries are available only for " .. SUPPORTED .. "; detected OS "
            .. tostring(RUNTIME.osType) .. " and architecture " .. tostring(RUNTIME.archType))
    end

    if RUNTIME.osType == "linux" then
        assert_host_runs_glibc_binaries()
    end

    return target
end

return M
