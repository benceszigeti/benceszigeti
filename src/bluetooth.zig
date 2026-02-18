const std = @import("std");
const linux = std.os.linux;

// ──────────────────────────────────────────────────────────────────────
// Linux Bluetooth protocol constants (from <bluetooth/bluetooth.h>)
// ──────────────────────────────────────────────────────────────────────
pub const BTPROTO_L2CAP: u32 = 0;
pub const BTPROTO_HCI: u32 = 1;
pub const BTPROTO_SCO: u32 = 2;
pub const BTPROTO_RFCOMM: u32 = 3;

pub const BT_SECURITY: u32 = 4;
pub const BT_SECURITY_LOW: u8 = 1;
pub const BT_SECURITY_MEDIUM: u8 = 2;
pub const BT_SECURITY_HIGH: u8 = 3;

pub const BDADDR_ANY = [6]u8{ 0, 0, 0, 0, 0, 0 };

// ──────────────────────────────────────────────────────────────────────
// sockaddr_rc — RFCOMM socket address  (from <bluetooth/rfcomm.h>)
//   struct sockaddr_rc {
//       sa_family_t  rc_family;   /* AF_BLUETOOTH */
//       bdaddr_t     rc_bdaddr;   /* 6-byte BT address */
//       uint8_t      rc_channel;  /* channel 1-30 */
//   };
// ──────────────────────────────────────────────────────────────────────
pub const sockaddr_rc = extern struct {
    rc_family: linux.sa_family_t = linux.AF.BLUETOOTH,
    rc_bdaddr: [6]u8 = BDADDR_ANY,
    rc_channel: u8 = 0,
};

// ──────────────────────────────────────────────────────────────────────
// bt_security — used with setsockopt to set security level
// ──────────────────────────────────────────────────────────────────────
pub const bt_security = extern struct {
    level: u8,
    key_size: u8 = 0,
};

pub const BtSocket = struct {
    fd: i32,

    pub const Error = error{
        SocketCreate,
        SetSockOpt,
        Bind,
        Listen,
        Accept,
        Connect,
        Send,
        Recv,
    };

    /// Create a Bluetooth RFCOMM stream socket.
    pub fn create() Error!BtSocket {
        const rc = linux.socket(linux.AF.BLUETOOTH, linux.SOCK.STREAM, BTPROTO_RFCOMM);
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("socket(): errno={d}", .{@intFromEnum(e)});
            return error.SocketCreate;
        }
        return .{ .fd = @intCast(rc) };
    }

    pub fn close(self: BtSocket) void {
        _ = linux.close(self.fd);
    }

    /// Disable pairing requirement by setting BT_SECURITY_LOW.
    pub fn setSecurityLow(self: BtSocket) Error!void {
        const sec = bt_security{ .level = BT_SECURITY_LOW };
        const rc = linux.setsockopt(
            self.fd,
            linux.SOL.BLUETOOTH,
            BT_SECURITY,
            @ptrCast(&sec),
            @sizeOf(bt_security),
        );
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("setsockopt(BT_SECURITY): errno={d}", .{@intFromEnum(e)});
            return error.SetSockOpt;
        }
    }

    /// Bind this socket to a local RFCOMM address (channel).
    pub fn bindRfcomm(self: BtSocket, channel: u8) Error!void {
        var addr = sockaddr_rc{
            .rc_family = linux.AF.BLUETOOTH,
            .rc_bdaddr = BDADDR_ANY,
            .rc_channel = channel,
        };
        const rc = linux.bind(
            self.fd,
            @ptrCast(&addr),
            @sizeOf(sockaddr_rc),
        );
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("bind(): errno={d}", .{@intFromEnum(e)});
            return error.Bind;
        }
    }

    pub fn listen(self: BtSocket, backlog: u32) Error!void {
        const rc = linux.listen(self.fd, backlog);
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("listen(): errno={d}", .{@intFromEnum(e)});
            return error.Listen;
        }
    }

    pub fn accept(self: BtSocket) Error!BtSocket {
        var peer_addr: sockaddr_rc = .{};
        var addr_len: linux.socklen_t = @sizeOf(sockaddr_rc);
        const rc = linux.accept(
            self.fd,
            @ptrCast(&peer_addr),
            &addr_len,
        );
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("accept(): errno={d}", .{@intFromEnum(e)});
            return error.Accept;
        }
        std.log.info("accepted connection from {s}", .{formatBdaddr(peer_addr.rc_bdaddr)});
        return .{ .fd = @intCast(rc) };
    }

    /// Connect to a remote RFCOMM endpoint.
    pub fn connectRfcomm(self: BtSocket, bdaddr: [6]u8, channel: u8) Error!void {
        var addr = sockaddr_rc{
            .rc_family = linux.AF.BLUETOOTH,
            .rc_bdaddr = bdaddr,
            .rc_channel = channel,
        };
        const rc = linux.connect(
            self.fd,
            @ptrCast(&addr),
            @sizeOf(sockaddr_rc),
        );
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("connect(): errno={d}", .{@intFromEnum(e)});
            return error.Connect;
        }
    }

    /// Send all bytes, retrying partial writes.
    pub fn sendAll(self: BtSocket, data: []const u8) Error!void {
        var sent: usize = 0;
        while (sent < data.len) {
            const rc = linux.write(self.fd, data[sent..].ptr, data.len - sent);
            const e = linux.E.init(rc);
            if (e != .SUCCESS) {
                std.log.err("write(): errno={d}", .{@intFromEnum(e)});
                return error.Send;
            }
            sent += rc;
        }
    }

    /// Receive up to buf.len bytes. Returns the number of bytes read, or 0 on EOF.
    pub fn recv(self: BtSocket, buf: []u8) Error!usize {
        const rc = linux.read(self.fd, buf.ptr, buf.len);
        const e = linux.E.init(rc);
        if (e != .SUCCESS) {
            std.log.err("read(): errno={d}", .{@intFromEnum(e)});
            return error.Recv;
        }
        return rc;
    }
};

// ──────────────────────────────────────────────────────────────────────
// Helpers
// ──────────────────────────────────────────────────────────────────────

/// Parse a Bluetooth address string "XX:XX:XX:XX:XX:XX" into 6 bytes
/// stored in little-endian order (as Linux bdaddr_t expects).
pub fn parseBdaddr(str: []const u8) ![6]u8 {
    if (str.len != 17) return error.InvalidAddress;
    var addr: [6]u8 = undefined;
    var byte_idx: usize = 5;
    var i: usize = 0;
    while (i < 17) : (i += 3) {
        const hi: u8 = @intCast(try hexVal(str[i]));
        const lo: u8 = @intCast(try hexVal(str[i + 1]));
        addr[byte_idx] = hi << 4 | lo;
        if (byte_idx == 0) break;
        byte_idx -= 1;
    }
    return addr;
}

fn hexVal(c: u8) !u4 {
    return switch (c) {
        '0'...'9' => @intCast(c - '0'),
        'a'...'f' => @intCast(c - 'a' + 10),
        'A'...'F' => @intCast(c - 'A' + 10),
        else => error.InvalidHex,
    };
}

const FmtBuf = [17]u8;

pub fn formatBdaddr(addr: [6]u8) FmtBuf {
    const hex = "0123456789ABCDEF";
    var buf: FmtBuf = undefined;
    var pos: usize = 0;
    var i: usize = 5;
    while (true) {
        buf[pos] = hex[addr[i] >> 4];
        buf[pos + 1] = hex[addr[i] & 0x0f];
        pos += 2;
        if (i == 0) break;
        buf[pos] = ':';
        pos += 1;
        i -= 1;
    }
    return buf;
}
