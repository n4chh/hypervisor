const std = @import("std");
const IMG_DIR_NAME = "img";

pub fn buildUefi(b: *std.Build) *std.Build.Step.Compile {
    // Create the bootloader executable
    const bootloader = b.addExecutable(.{
        .name = "BOOTX64.EFI",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bootloader/boot.zig"),
            .target = b.resolveTargetQuery(.{
                .cpu_arch = .x86_64,
                .os_tag = .uefi,
            }),
            // .optimize = b.standardOptimizeOption(.{}),
            .optimize = .Debug,
            // .optimize = b.standardOptimizeOption(.{.preferred_optimize_mode = .Debug}),
            .dwarf_format = .@"64",
        }),
        .linkage = .static,
        // At the moment we didn't fell into any issue of lldb not dettecting debug symbols
        // However Zig version we use doesn't use llvm backend. If issues arise uncomment this lines
        .use_lld = true,
        .use_llvm = true,
    });
    b.installArtifact(bootloader);

    // Place the executable in the EFI fs
    const install_bootloader = b.addInstallFile(
        bootloader.getEmittedBin(),
        b.fmt("{s}/efi/boot/{s}", .{ IMG_DIR_NAME, bootloader.name }),
    );

    b.getInstallStep().dependOn(&install_bootloader.step);
    return bootloader;
}

pub fn setupKernelTests(b: *std.Build) *std.Build.Step.Compile {
    const kernel_tests = b.addTest(.{
        .name = "k-test",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/kernel/main.zig"),
            .target = b.resolveTargetQuery(.{}),
            .optimize = b.standardOptimizeOption(.{}),
        }),
        .use_lld = true,
        .use_llvm = true,
    });
    return kernel_tests;
}

pub fn setupBootloaderTests(b: *std.Build) *std.Build.Step.Compile {
    const bl_tests = b.addTest(.{
        .name = "test",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/bootloader/boot.zig"),
            .target = b.resolveTargetQuery(.{}),
        }),
        .use_lld = true,
        .use_llvm = true,
    });
    return bl_tests;
}

pub fn buildKernel(b: *std.Build) *std.Build.Step.Compile {
    // Create the kernel executable
    const kernel = b.addExecutable(.{
        .name = "kernel.elf",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/kernel/main.zig"),
            .target = b.resolveTargetQuery(.{
                .os_tag = .freestanding,
                .cpu_arch = .x86_64,
                .ofmt = .elf,
            }),
            .code_model = .kernel,
        }),
        .linkage = .static,
        // MUST HAVE. normal Entry file 
        // see https://github.com/ziglang/zig/issues/24717
        .use_lld = true,
        .use_llvm = true,
    });
    kernel.entry = .{ .symbol_name = "kernelEntry" };
    kernel.linker_script = b.path("src/kernel/linker.ld");
    b.installArtifact(kernel);
    // Place the kernel inside EFI
    const install_kernel = b.addInstallFile(
        kernel.getEmittedBin(),
        b.fmt("{s}/{s}", .{ IMG_DIR_NAME, kernel.name }),
    );
    b.getInstallStep().dependOn(&install_kernel.step);

    return kernel;
}

pub fn build(b: *std.Build) void {
    const ovmf_path = b.option([]const u8, "ovmf-path", "Path to OVMF firmware file") orelse findOvmfPath(b);
    // const log_level_str = b.option([]const u8, "log-level", "Log level of the application.") orelse "info";
    // const log_level: std.log.Level = std.meta.stringToEnum(std.log.Level, log_level_str) orelse @panic("Invalid log level provided");
    const log_level = b.option(std.log.Level, "log-level", "Log level of the application.") orelse std.log.Level.info;
    const colored_output_str = b.option(bool, "color", "Colored output") orelse false;

    const build_options = b.addOptions();
    build_options.addOption(std.log.Level, "log_level", log_level);
    build_options.addOption(bool, "colored_output", colored_output_str);

    const bootloader = buildUefi(b);
    const kernel = buildKernel(b);

    // SETUP TESTS
    const bl_tests = setupBootloaderTests(b);
    const kernel_tests = setupKernelTests(b);

    const run_bl_tests = b.addRunArtifact(bl_tests);
    const bl_tests_step = b.step("bl-test", "Run bootloader tests");
    bl_tests_step.dependOn(&run_bl_tests.step);
    const run_kernel_tests = b.addRunArtifact(kernel_tests);
    const kernel_tests_step = b.step("k-test", "Run kernel tests");
    kernel_tests_step.dependOn(&run_kernel_tests.step);
    const tests_step = b.step("test", "Run all tests");
    tests_step.dependOn(bl_tests_step);
    tests_step.dependOn(kernel_tests_step);
    
    // HANDLING IMPORTS
    // Add bootloader module
    const bootloader_module = b.createModule(.{
        .root_source_file = b.path("src/bootloader/defs.zig")
    });
    kernel.root_module.addImport("bootloader", bootloader_module);
    kernel.root_module.addImport("bootloader", bootloader_module);
    kernel_tests.root_module.addImport("bootloader", bootloader_module);
    // Add kernel module to avoid relative imports inside the kernel
    // files
    const kernel_module = b.createModule(.{
        .root_source_file = b.path("src/kernel/kernel.zig")
    });
    kernel_module.addImport("kernel", kernel_module);
    kernel.root_module.addImport("kernel", kernel_module);
    kernel_tests.root_module.addImport("kernel", kernel_module);
    // Adding BuildOptions
    kernel_tests.root_module.addOptions("build_options", build_options);
    bl_tests.root_module.addOptions("build_options", build_options);

    build_options.addOption([]const u8, "kernel_main", kernel.name);
    build_options.addOption([]const u8, "kernel_path", b.fmt("{s}/{s}", .{ IMG_DIR_NAME, kernel.name }));
    bootloader.root_module.addOptions("build_options", build_options);
    kernel.root_module.addOptions("build_options", build_options);
    kernel_module.addOptions("build_options", build_options);


    const qemu_args = [_][]const u8{
        "qemu-system-x86_64",
        "-m",
        "512M",
        "-bios",
        ovmf_path,
        // "-drive",
        // "if=pflash,format=raw,unit=0,file.filename=" ++ ovmf_path ++ ",file.locking=off,readonly=on",
        "-nographic",
        "-serial",
        "mon:stdio",
        "-no-reboot",
        "-enable-kvm",
        "-cpu",
        "host",
    };
    const macos_qemu_args = [_][]const u8{
        "qemu-system-x86_64",
        "-m",
        "512M",
        "-L",
        "/Users/nachh/Library/Containers/com.utmapp.UTM/Data/Library/Caches/qemu",
        "-nographic",
        "-serial",
        "mon:stdio",
        "-no-reboot",
        "-drive",
        "if=pflash,format=raw,unit=0,file.filename=/Users/nachh/Library/Containers/com.utmapp.UTM/Data/Library/Caches/qemu/edk2-x86_64-code.fd,file.locking=off,readonly=on",
        // "if=pflash,format=raw,unit=0,file.filename=" ++ ovmf_path ++ ",file.locking=off,readonly=on",
    };

    const img_wf = b.addWriteFiles();
    _ = img_wf.addCopyFile(kernel.getEmittedBin(), kernel.name);
    _ = img_wf.addCopyFile(bootloader.getEmittedBin(), b.fmt("efi/boot/{s}", .{bootloader.name}));

    var qemu_cmd: *std.Build.Step.Run = undefined;
    if (b.graph.host.result.os.tag == .macos) {
        qemu_cmd = b.addSystemCommand(&macos_qemu_args);
    } else {
        qemu_cmd = b.addSystemCommand(&qemu_args);
    }
    qemu_cmd.step.dependOn(b.getInstallStep());
    qemu_cmd.addArg("-drive");
    qemu_cmd.addDirectoryArg2(img_wf.getDirectory(), .{
        .prefix = "file=fat:rw:",
        .suffix = ",format=raw",
    });
    const run_qemu_step = b.step("run", "Run QEMU");
    run_qemu_step.dependOn(&qemu_cmd.step);

    var debug_qemu_cmd: *std.Build.Step.Run = undefined;
    if (b.graph.host.result.os.tag == .macos) {
        debug_qemu_cmd = b.addSystemCommand(&macos_qemu_args ++ [_][]const u8{"-S"});
    } else {
        debug_qemu_cmd = b.addSystemCommand(&qemu_args ++ [_][]const u8{"-S", "-s"});
    }
    debug_qemu_cmd.addArg("-drive");
    debug_qemu_cmd.addDirectoryArg2(img_wf.getDirectory(), .{
        .prefix = "file=fat:rw:",
        .suffix = ",format=raw",
    });
    debug_qemu_cmd.step.dependOn(b.getInstallStep());

    const debug_qemu_step = b.step("debug", "Run QEMU and stop execution before boot.");
    debug_qemu_step.dependOn(&debug_qemu_cmd.step);
    b.installDirectory(.{
        .install_dir = .prefix,
        .install_subdir = IMG_DIR_NAME,
        .source_dir = img_wf.getDirectory(),
    });
}

// Find OVMF firmware device
fn findOvmfPath(b: *std.Build) []const u8 {
    const candidates: []const []const u8 = switch (b.graph.host.result.os.tag) {
        .macos => &.{
            // Unsure if this one can be resolved by using env variables
            "/Users/nachh/Library/Containers/com.utmapp.UTM/Data/Library/Caches/qemu/edk2-x86_64-code.fd", // UTM
            "/opt/homebrew/share/qemu/edk2-x86_64-code.fd", // Homebrew (Apple Silicon)
            "/usr/local/share/qemu/edk2-x86_64-code.fd", // Homebrew (Intel)
        },
        .linux => &.{
            "/usr/share/edk2-ovmf/OVMF_CODE.fd", // Gentoo
            "/usr/share/edk2/ovmf/OVMF_CODE.fd", // Fedora
            "/usr/share/OVMF/OVMF_CODE.fd", // Debian/Ubuntu
            "/usr/share/ovmf/OVMF.fd", // Ubuntu (alt)
            "/usr/share/edk2-ovmf/x64/OVMF_CODE.fd", // Arch
        },
        else => &.{},
    };
    for (candidates) |path| {
        std.Io.Dir.accessAbsolute(std.Io.Threaded.global_single_threaded.io(), path, .{}) catch continue;
        return path;
    }
    std.debug.print(
        \\error: OVMF firmware not found. Specify the path manually with:
        \\  zig build -Dovmf-path=<path>
        \\
    , .{});
    std.process.exit(1);
}
