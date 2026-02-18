const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const bt_mod = b.addModule("bluetooth", .{
        .root_source_file = b.path("src/bluetooth.zig"),
        .target = target,
        .optimize = optimize,
    });

    const receiver = b.addExecutable(.{
        .name = "bt-receiver",
        .root_source_file = b.path("src/receiver.zig"),
        .target = target,
        .optimize = optimize,
    });
    receiver.root_module.addImport("bluetooth", bt_mod);
    b.installArtifact(receiver);

    const sender = b.addExecutable(.{
        .name = "bt-sender",
        .root_source_file = b.path("src/sender.zig"),
        .target = target,
        .optimize = optimize,
    });
    sender.root_module.addImport("bluetooth", bt_mod);
    b.installArtifact(sender);

    const run_receiver = b.addRunArtifact(receiver);
    run_receiver.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_receiver.addArgs(args);
    const run_receiver_step = b.step("receiver", "Run the Bluetooth receiver (server)");
    run_receiver_step.dependOn(&run_receiver.step);

    const run_sender = b.addRunArtifact(sender);
    run_sender.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_sender.addArgs(args);
    const run_sender_step = b.step("sender", "Run the Bluetooth sender (client)");
    run_sender_step.dependOn(&run_sender.step);
}
