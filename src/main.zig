const std = @import("std");

const c = @cImport({
    @cInclude("sys/socket.h");
    @cInclude("unistd.h");
});

const AF_BLUETOOTH: c_int = 31;
const SOCK_SEQPACKET: c_int = 5;
const BTPROTO_L2CAP: c_int = 0;
const SOL_BLUETOOTH: c_int = 274;
const BT_SECURITY: c_int = 4;
const BT_SECURITY_LOW: u8 = 1;
const DEFAULT_PSM: u16 = 0x1001;
const HELLO_MESSAGE = "hello world";

const BtSecurity = extern struct {
    level: u8,
    key_size: u8,
};

const SockAddrL2 = extern struct {
    l2_family: u16,
    l2_psm: u16,
    l2_bdaddr: [6]u8,
    l2_cid: u16,
    l2_bdaddr_type: u8,
};

const AppError = error{
    InvalidArguments,
    InvalidAddress,
    InvalidPsm,
    SyscallFailed,
};

pub fn main() !void {
    const argv = try std.process.argsAlloc(std.heap.page_allocator);
    defer std.process.argsFree(std.heap.page_allocator, argv);

    if (argv.len < 2) {
        printUsage(argv[0]);
        return AppError.InvalidArguments;
    }

    if (std.mem.eql(u8, argv[1], "server")) {
        const psm = if (argv.len >= 3) try parsePsm(argv[2]) else DEFAULT_PSM;
        try runServer(psm);
        return;
    }

    if (std.mem.eql(u8, argv[1], "client")) {
        if (argv.len < 3) {
            printUsage(argv[0]);
            return AppError.InvalidArguments;
        }

        const remote_bdaddr = try parseBdaddr(argv[2]);
        const psm = if (argv.len >= 4) try parsePsm(argv[3]) else DEFAULT_PSM;
        try runClient(remote_bdaddr, psm);
        return;
    }

    printUsage(argv[0]);
    return AppError.InvalidArguments;
}

fn runServer(psm: u16) !void {
    const server_fd = c.socket(AF_BLUETOOTH, SOCK_SEQPACKET, BTPROTO_L2CAP);
    if (server_fd < 0) {
        std.log.err("socket() failed in server mode", .{});
        return AppError.SyscallFailed;
    }
    defer _ = c.close(server_fd);

    try setNoPairing(server_fd);

    var local_addr = SockAddrL2{
        .l2_family = @as(u16, @intCast(AF_BLUETOOTH)),
        .l2_psm = std.mem.nativeToLittle(u16, psm),
        .l2_bdaddr = [_]u8{0} ** 6, // BDADDR_ANY
        .l2_cid = 0,
        .l2_bdaddr_type = 0,
    };

    const bind_rc = c.bind(
        server_fd,
        @ptrCast(&local_addr),
        @as(c.socklen_t, @intCast(@sizeOf(SockAddrL2))),
    );
    if (bind_rc != 0) {
        std.log.err("bind() failed in server mode", .{});
        return AppError.SyscallFailed;
    }

    if (c.listen(server_fd, 1) != 0) {
        std.log.err("listen() failed in server mode", .{});
        return AppError.SyscallFailed;
    }

    std.log.info("server listening on L2CAP PSM 0x{x}", .{psm});

    var peer_addr: SockAddrL2 = undefined;
    var peer_len: c.socklen_t = @as(c.socklen_t, @intCast(@sizeOf(SockAddrL2)));
    const client_fd = c.accept(
        server_fd,
        @ptrCast(&peer_addr),
        &peer_len,
    );
    if (client_fd < 0) {
        std.log.err("accept() failed in server mode", .{});
        return AppError.SyscallFailed;
    }
    defer _ = c.close(client_fd);

    var recv_buf: [256]u8 = undefined;
    const recv_len = c.recv(client_fd, recv_buf[0..].ptr, recv_buf.len, 0);
    if (recv_len < 0) {
        std.log.err("recv() failed in server mode", .{});
        return AppError.SyscallFailed;
    }

    const recv_slice = recv_buf[0..@as(usize, @intCast(recv_len))];
    std.log.info("server received: {s}", .{recv_slice});

    const send_len = c.send(client_fd, HELLO_MESSAGE.ptr, HELLO_MESSAGE.len, 0);
    if (send_len < 0 or @as(usize, @intCast(send_len)) != HELLO_MESSAGE.len) {
        std.log.err("send() failed in server mode", .{});
        return AppError.SyscallFailed;
    }

    std.log.info("server replied: {s}", .{HELLO_MESSAGE});
}

fn runClient(remote_bdaddr: [6]u8, psm: u16) !void {
    const client_fd = c.socket(AF_BLUETOOTH, SOCK_SEQPACKET, BTPROTO_L2CAP);
    if (client_fd < 0) {
        std.log.err("socket() failed in client mode", .{});
        return AppError.SyscallFailed;
    }
    defer _ = c.close(client_fd);

    try setNoPairing(client_fd);

    var remote_addr = SockAddrL2{
        .l2_family = @as(u16, @intCast(AF_BLUETOOTH)),
        .l2_psm = std.mem.nativeToLittle(u16, psm),
        .l2_bdaddr = remote_bdaddr,
        .l2_cid = 0,
        .l2_bdaddr_type = 0,
    };

    const connect_rc = c.connect(
        client_fd,
        @ptrCast(&remote_addr),
        @as(c.socklen_t, @intCast(@sizeOf(SockAddrL2))),
    );
    if (connect_rc != 0) {
        std.log.err("connect() failed in client mode", .{});
        return AppError.SyscallFailed;
    }

    const sent = c.send(client_fd, HELLO_MESSAGE.ptr, HELLO_MESSAGE.len, 0);
    if (sent < 0 or @as(usize, @intCast(sent)) != HELLO_MESSAGE.len) {
        std.log.err("send() failed in client mode", .{});
        return AppError.SyscallFailed;
    }
    std.log.info("client sent: {s}", .{HELLO_MESSAGE});

    var recv_buf: [256]u8 = undefined;
    const recv_len = c.recv(client_fd, recv_buf[0..].ptr, recv_buf.len, 0);
    if (recv_len < 0) {
        std.log.err("recv() failed in client mode", .{});
        return AppError.SyscallFailed;
    }

    const recv_slice = recv_buf[0..@as(usize, @intCast(recv_len))];
    std.log.info("client received: {s}", .{recv_slice});
}

fn setNoPairing(fd: c_int) !void {
    var sec = BtSecurity{
        .level = BT_SECURITY_LOW,
        .key_size = 0,
    };
    const rc = c.setsockopt(
        fd,
        SOL_BLUETOOTH,
        BT_SECURITY,
        @ptrCast(&sec),
        @as(c.socklen_t, @intCast(@sizeOf(BtSecurity))),
    );
    if (rc != 0) {
        std.log.err("setsockopt(BT_SECURITY_LOW) failed", .{});
        return AppError.SyscallFailed;
    }
}

fn parseBdaddr(text: []const u8) ![6]u8 {
    var out: [6]u8 = undefined;
    var parts = std.mem.splitScalar(u8, text, ':');
    var count: usize = 0;

    while (parts.next()) |part| {
        if (count >= 6 or part.len != 2) {
            return AppError.InvalidAddress;
        }
        const parsed = std.fmt.parseInt(u8, part, 16) catch return AppError.InvalidAddress;
        // BlueZ stores byte order opposite of printable XX:XX:... format.
        out[5 - count] = parsed;
        count += 1;
    }

    if (count != 6) {
        return AppError.InvalidAddress;
    }
    return out;
}

fn parsePsm(text: []const u8) !u16 {
    const value = if (std.mem.startsWith(u8, text, "0x") or std.mem.startsWith(u8, text, "0X"))
        std.fmt.parseInt(u16, text[2..], 16) catch return AppError.InvalidPsm
    else
        std.fmt.parseInt(u16, text, 10) catch return AppError.InvalidPsm;

    // L2CAP PSM must be odd and its high octet must have LSB = 0.
    if ((value & 0x0001) == 0 or (value & 0x0100) != 0) {
        return AppError.InvalidPsm;
    }
    return value;
}

fn printUsage(arg0: []const u8) void {
    std.log.info(
        \\Usage:
        \\  {s} server [psm]
        \\  {s} client <remote-bdaddr> [psm]
        \\
        \\Examples:
        \\  {s} server 0x1001
        \\  {s} client AA:BB:CC:DD:EE:FF 0x1001
        \\
        \\The socket is configured with BT_SECURITY_LOW to allow an unpaired plaintext link.
    ,
        .{ arg0, arg0, arg0, arg0 },
    );
}
