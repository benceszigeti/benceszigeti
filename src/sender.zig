const std = @import("std");
const bt = @import("bluetooth");

const DEFAULT_CHANNEL: u8 = 1;
const MESSAGE = "Hello, World! (sent over Bluetooth without pairing)";

pub fn main() !void {
    const stdout = std.io.getStdOut().writer();

    var args = std.process.args();
    _ = args.skip();
    const target_addr_str = args.next() orelse {
        try stdout.print(
            \\
            \\  Usage: bt-sender <bluetooth-address>
            \\
            \\  Example:
            \\    bt-sender AA:BB:CC:DD:EE:FF
            \\
            \\  The receiver must be running on the target device.
            \\  Discover nearby devices with:
            \\    hcitool scan
            \\
            \\
        , .{});
        return;
    };

    const dest = bt.parseBdaddr(target_addr_str) catch {
        try stdout.print("error: invalid Bluetooth address \"{s}\".\n", .{target_addr_str});
        try stdout.print("       Expected format: XX:XX:XX:XX:XX:XX\n", .{});
        return;
    };

    try stdout.print(
        \\
        \\  Bluetooth RFCOMM Sender (no pairing)
        \\  ────────────────────────────────────
        \\  Target : {s}
        \\  Channel: {d}
        \\  Message: "{s}"
        \\
        \\
    , .{ bt.formatBdaddr(dest), DEFAULT_CHANNEL, MESSAGE });

    const sock = bt.BtSocket.create() catch |e| {
        try stdout.print("error: could not create Bluetooth socket ({s}).\n", .{@errorName(e)});
        try stdout.print("       Make sure your kernel has Bluetooth/RFCOMM support.\n", .{});
        return;
    };
    defer sock.close();

    sock.setSecurityLow() catch |e| {
        try stdout.print("warning: could not set BT_SECURITY_LOW ({s}), pairing may be required.\n", .{@errorName(e)});
    };

    try stdout.print("  Connecting ...\n", .{});

    sock.connectRfcomm(dest, DEFAULT_CHANNEL) catch |e| {
        try stdout.print("error: connect failed ({s}).\n", .{@errorName(e)});
        try stdout.print("       Is the receiver running on the target device?\n", .{});
        return;
    };

    try stdout.print("  Connected! Sending message ...\n", .{});

    sock.sendAll(MESSAGE) catch |e| {
        try stdout.print("error: send failed ({s}).\n", .{@errorName(e)});
        return;
    };

    try stdout.print("  → sent {d} bytes: \"{s}\"\n", .{ MESSAGE.len, MESSAGE });
    try stdout.print("\n  Done.\n", .{});
}
