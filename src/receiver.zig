const std = @import("std");
const bt = @import("bluetooth");

const DEFAULT_CHANNEL: u8 = 1;

pub fn main() !void {
    const stdout = std.io.getStdOut().writer();

    try stdout.print(
        \\
        \\  Bluetooth RFCOMM Receiver (no pairing)
        \\  ───────────────────────────────────────
        \\  Listening on RFCOMM channel {d} ...
        \\
        \\
    , .{DEFAULT_CHANNEL});

    const sock = bt.BtSocket.create() catch |e| {
        try stdout.print("error: could not create Bluetooth socket ({s}).\n", .{@errorName(e)});
        try stdout.print("       Make sure your kernel has Bluetooth/RFCOMM support.\n", .{});
        return;
    };
    defer sock.close();

    sock.setSecurityLow() catch |e| {
        try stdout.print("warning: could not set BT_SECURITY_LOW ({s}), pairing may be required.\n", .{@errorName(e)});
    };

    sock.bindRfcomm(DEFAULT_CHANNEL) catch |e| {
        try stdout.print("error: bind failed ({s}).\n", .{@errorName(e)});
        return;
    };

    sock.listen(1) catch |e| {
        try stdout.print("error: listen failed ({s}).\n", .{@errorName(e)});
        return;
    };

    try stdout.print("  Waiting for a connection ...\n", .{});

    const client = sock.accept() catch |e| {
        try stdout.print("error: accept failed ({s}).\n", .{@errorName(e)});
        return;
    };
    defer client.close();

    try stdout.print("  Connected! Reading data ...\n\n", .{});

    var buf: [1024]u8 = undefined;
    while (true) {
        const n = client.recv(&buf) catch |e| {
            try stdout.print("error: recv failed ({s}).\n", .{@errorName(e)});
            return;
        };
        if (n == 0) break;
        try stdout.print("  ← received {d} bytes: \"{s}\"\n", .{ n, buf[0..n] });
    }

    try stdout.print("\n  Connection closed.\n", .{});
}
