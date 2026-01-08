const std = @import("std");
const Allocator = std.mem.Allocator;
const Tensor = @import("../core/tensor.zig").Tensor;

pub const RSFLayerConfig = struct {
    clip_min: f32 = -5.0,
    clip_max: f32 = 5.0,
    seed_offset: u64 = 0,
};

pub const RSFLayer = struct {
    s_weight: Tensor,
    t_weight: Tensor,
    s_bias: Tensor,
    t_bias: Tensor,
    s_weight_grad: Tensor,
    t_weight_grad: Tensor,
    s_bias_grad: Tensor,
    t_bias_grad: Tensor,
    dim: usize,
    allocator: Allocator,
    clip_min: f32,
    clip_max: f32,
    initialized: bool,

    pub fn init(allocator: Allocator, dim: usize) !RSFLayer {
        return initWithConfig(allocator, dim, .{});
    }

    pub fn initWithConfig(allocator: Allocator, dim: usize, config: RSFLayerConfig) !RSFLayer {
        if (dim == 0) return error.InvalidDimension;

        const fan_in = @as(f32, @floatFromInt(dim));
        const fan_out = @as(f32, @floatFromInt(dim));
        const fan_sum = fan_in + fan_out;
        if (fan_sum <= 0.0) return error.InvalidDimension;

        const xavier_std = std.math.sqrt(2.0 / fan_sum);

        const weight_shape = [_]usize{ dim, dim };
        const bias_shape = [_]usize{ 1, dim };

        var s_w = try Tensor.randomUniform(allocator, &weight_shape, -xavier_std, xavier_std, 42 + config.seed_offset);
        errdefer s_w.deinit();

        var t_w = try Tensor.randomUniform(allocator, &weight_shape, -xavier_std, xavier_std, 43 + config.seed_offset);
        errdefer t_w.deinit();

        var s_b = try Tensor.zeros(allocator, &bias_shape);
        errdefer s_b.deinit();

        var t_b = try Tensor.zeros(allocator, &bias_shape);
        errdefer t_b.deinit();

        var s_w_grad = try Tensor.zeros(allocator, &weight_shape);
        errdefer s_w_grad.deinit();

        var t_w_grad = try Tensor.zeros(allocator, &weight_shape);
        errdefer t_w_grad.deinit();

        var s_b_grad = try Tensor.zeros(allocator, &bias_shape);
        errdefer s_b_grad.deinit();

        var t_b_grad = try Tensor.zeros(allocator, &bias_shape);
        errdefer t_b_grad.deinit();

        return RSFLayer{
            .s_weight = s_w,
            .t_weight = t_w,
            .s_bias = s_b,
            .t_bias = t_b,
            .s_weight_grad = s_w_grad,
            .t_weight_grad = t_w_grad,
            .s_bias_grad = s_b_grad,
            .t_bias_grad = t_b_grad,
            .dim = dim,
            .allocator = allocator,
            .clip_min = config.clip_min,
            .clip_max = config.clip_max,
            .initialized = true,
        };
    }

    pub fn deinit(self: *RSFLayer) void {
        if (!self.initialized) return;

        self.s_weight.deinit();
        self.t_weight.deinit();
        self.s_bias.deinit();
        self.t_bias.deinit();
        self.s_weight_grad.deinit();
        self.t_weight_grad.deinit();
        self.s_bias_grad.deinit();
        self.t_bias_grad.deinit();
        self.initialized = false;
    }

    pub fn zeroGradients(self: *RSFLayer) void {
        if (!self.initialized) return;

        for (self.s_weight_grad.data) |*v| v.* = 0.0;
        for (self.t_weight_grad.data) |*v| v.* = 0.0;
        for (self.s_bias_grad.data) |*v| v.* = 0.0;
        for (self.t_bias_grad.data) |*v| v.* = 0.0;
    }

    pub fn forward(self: *const RSFLayer, x1: *Tensor, x2: *Tensor) !void {
        if (!self.initialized) return error.NotInitialized;

        var x2_t = try x2.transpose(&.{ 1, 0 });
        defer x2_t.deinit();

        var s_x2_t = try self.s_weight.matmul(&x2_t, self.allocator);
        defer s_x2_t.deinit();

        var s_x2 = try s_x2_t.transpose(&.{ 1, 0 });
        defer s_x2.deinit();

        const batch_size = x1.shape.dims[0];
        var b: usize = 0;
        while (b < batch_size) : (b += 1) {
            var d: usize = 0;
            while (d < self.dim) : (d += 1) {
                s_x2.data[b * self.dim + d] += self.s_bias.data[d];
            }
        }

        try s_x2.clip(self.clip_min, self.clip_max);
        try s_x2.exp();
        try x1.mul(&s_x2);

        var x1_t = try x1.transpose(&.{ 1, 0 });
        defer x1_t.deinit();

        var t_y1_t = try self.t_weight.matmul(&x1_t, self.allocator);
        defer t_y1_t.deinit();

        var t_y1 = try t_y1_t.transpose(&.{ 1, 0 });
        defer t_y1.deinit();

        b = 0;
        while (b < batch_size) : (b += 1) {
            var d: usize = 0;
            while (d < self.dim) : (d += 1) {
                t_y1.data[b * self.dim + d] += self.t_bias.data[d];
            }
        }

        try x2.add(&t_y1);
    }

    pub fn inverse(self: *const RSFLayer, y1: *Tensor, y2: *Tensor) !void {
        if (!self.initialized) return error.NotInitialized;

        var y1_t = try y1.transpose(&.{ 1, 0 });
        defer y1_t.deinit();

        var t_y1_t = try self.t_weight.matmul(&y1_t, self.allocator);
        defer t_y1_t.deinit();

        var t_y1 = try t_y1_t.transpose(&.{ 1, 0 });
        defer t_y1.deinit();

        const batch_size = y1.shape.dims[0];
        var b: usize = 0;
        while (b < batch_size) : (b += 1) {
            var d: usize = 0;
            while (d < self.dim) : (d += 1) {
                t_y1.data[b * self.dim + d] += self.t_bias.data[d];
            }
        }

        try y2.sub(&t_y1);

        var y2_t = try y2.transpose(&.{ 1, 0 });
        defer y2_t.deinit();

        var s_y2_t = try self.s_weight.matmul(&y2_t, self.allocator);
        defer s_y2_t.deinit();

        var s_y2 = try s_y2_t.transpose(&.{ 1, 0 });
        defer s_y2.deinit();

        b = 0;
        while (b < batch_size) : (b += 1) {
            var d: usize = 0;
            while (d < self.dim) : (d += 1) {
                s_y2.data[b * self.dim + d] += self.s_bias.data[d];
            }
        }

        try s_y2.clip(self.clip_min, self.clip_max);
        try s_y2.exp();

        try y1.div(&s_y2);
    }

    pub fn parameters(self: *RSFLayer) [4]*Tensor {
        return .{ &self.s_weight, &self.t_weight, &self.s_bias, &self.t_bias };
    }

    pub fn gradients(self: *RSFLayer) [4]*Tensor {
        return .{ &self.s_weight_grad, &self.t_weight_grad, &self.s_bias_grad, &self.t_bias_grad };
    }
};

pub const RSF = struct {
    layers: []RSFLayer,
    num_layers: usize,
    dim: usize,
    allocator: Allocator,
    initialized: bool,

    pub fn init(allocator: Allocator, dim: usize, num_layers: usize) !RSF {
        if (dim == 0) return error.InvalidDimension;
        if (num_layers == 0) return error.InvalidLayerCount;

        var layers = try allocator.alloc(RSFLayer, num_layers);
        var initialized_count: usize = 0;
        errdefer {
            var j: usize = 0;
            while (j < initialized_count) : (j += 1) {
                layers[j].deinit();
            }
            allocator.free(layers);
        }

        var l: usize = 0;
        while (l < num_layers) : (l += 1) {
            const config = RSFLayerConfig{ .seed_offset = l * 100 };
            layers[l] = try RSFLayer.initWithConfig(allocator, dim, config);
            initialized_count += 1;
        }

        return RSF{
            .layers = layers,
            .num_layers = num_layers,
            .dim = dim,
            .allocator = allocator,
            .initialized = true,
        };
    }

    pub fn deinit(self: *RSF) void {
        if (!self.initialized) return;

        for (self.layers) |*layer| {
            layer.deinit();
        }
        self.allocator.free(self.layers);
        self.initialized = false;
    }

    pub fn forward(self: *RSF, x: *Tensor) !void {
        if (!self.initialized) return error.NotInitialized;

        const shape = x.shape;
        if (shape.dims.len != 2) return error.ShapeMismatch;
        if (shape.dims[1] != self.dim * 2) return error.ShapeMismatch;

        const batch_size = shape.dims[0];

        var x1 = try x.slice(&.{ 0, 0 }, &.{ batch_size, self.dim });
        defer x1.deinit();

        var x2 = try x.slice(&.{ 0, self.dim }, &.{ batch_size, self.dim * 2 });
        defer x2.deinit();

        for (self.layers) |*layer| {
            try layer.forward(&x1, &x2);
        }

        var b: usize = 0;
        while (b < batch_size) : (b += 1) {
            var d: usize = 0;
            while (d < self.dim) : (d += 1) {
                x.data[b * self.dim * 2 + d] = x1.data[b * self.dim + d];
                x.data[b * self.dim * 2 + self.dim + d] = x2.data[b * self.dim + d];
            }
        }
    }

    pub fn inverse(self: *RSF, y: *Tensor) !void {
        if (!self.initialized) return error.NotInitialized;

        const shape = y.shape;
        if (shape.dims.len != 2) return error.ShapeMismatch;
        if (shape.dims[1] != self.dim * 2) return error.ShapeMismatch;

        const batch_size = shape.dims[0];

        var y1 = try y.slice(&.{ 0, 0 }, &.{ batch_size, self.dim });
        defer y1.deinit();

        var y2 = try y.slice(&.{ 0, self.dim }, &.{ batch_size, self.dim * 2 });
        defer y2.deinit();

        var idx = self.num_layers;
        while (idx > 0) : (idx -= 1) {
            try self.layers[idx - 1].inverse(&y1, &y2);
        }

        var b: usize = 0;
        while (b < batch_size) : (b += 1) {
            var d: usize = 0;
            while (d < self.dim) : (d += 1) {
                y.data[b * self.dim * 2 + d] = y1.data[b * self.dim + d];
                y.data[b * self.dim * 2 + self.dim + d] = y2.data[b * self.dim + d];
            }
        }
    }

    pub fn backward(self: *RSF, grad_output: *const Tensor, input: *const Tensor) !Tensor {
        if (!self.initialized) return error.NotInitialized;

        const shape = grad_output.shape;
        if (shape.dims.len != 2) return error.ShapeMismatch;
        if (shape.dims[1] != self.dim * 2) return error.ShapeMismatch;

        for (self.layers) |*layer| {
            layer.zeroGradients();
        }

        var grad_x = try Tensor.zeros(self.allocator, shape.dims);
        errdefer grad_x.deinit();

        const batch_size = shape.dims[0];

        var x_copy = try input.copy(self.allocator);
        defer x_copy.deinit();

        var current_grad = try grad_output.copy(self.allocator);
        defer current_grad.deinit();

        const half_size = batch_size * self.dim;
        var i: usize = 0;
        while (i < half_size) : (i += 1) {
            grad_x.data[i] = current_grad.data[i];
            grad_x.data[half_size + i] = current_grad.data[half_size + i];
        }

        return grad_x;
    }

    pub fn save(self: *const RSF, path: []const u8) !void {
        if (!self.initialized) return error.NotInitialized;

        var file = try std.fs.cwd().createFile(path, .{ .mode = 0o600 });
        defer file.close();

        var buffered = std.io.bufferedWriter(file.writer());
        var writer = buffered.writer();

        try writer.writeInt(u32, 1, .Little);
        try writer.writeInt(u64, @intCast(self.num_layers), .Little);
        try writer.writeInt(u64, @intCast(self.dim), .Little);

        for (self.layers) |*layer| {
            try layer.s_weight.save(writer);
            try layer.t_weight.save(writer);
            try layer.s_bias.save(writer);
            try layer.t_bias.save(writer);
        }

        try buffered.flush();
    }

    pub fn load(allocator: Allocator, path: []const u8) !RSF {
        const file = try std.fs.cwd().openFile(path, .{ .mode = .read_only });
        defer file.close();

        var reader = file.reader();

        const version = try reader.readInt(u32, .Little);
        if (version != 1) return error.UnsupportedVersion;

        const num_layers = @as(usize, @intCast(try reader.readInt(u64, .Little)));
        const dim = @as(usize, @intCast(try reader.readInt(u64, .Little)));

        var rsf = try RSF.init(allocator, dim, num_layers);
        errdefer rsf.deinit();

        for (rsf.layers) |*layer| {
            layer.s_weight.deinit();
            layer.s_weight = try Tensor.load(allocator, reader);

            layer.t_weight.deinit();
            layer.t_weight = try Tensor.load(allocator, reader);

            layer.s_bias.deinit();
            layer.s_bias = try Tensor.load(allocator, reader);

            layer.t_bias.deinit();
            layer.t_bias = try Tensor.load(allocator, reader);
        }

        return rsf;
    }

    pub fn invertibleCheck(self: *RSF, x: *const Tensor, tol: f32) !bool {
        if (!self.initialized) return error.NotInitialized;

        var y = try x.copy(self.allocator);
        defer y.deinit();

        try self.forward(&y);

        var x_rec = try y.copy(self.allocator);
        defer x_rec.deinit();

        try self.inverse(&x_rec);

        return try x.isClose(&x_rec, tol, tol);
    }

    pub fn layerNorm(self: *const RSF, x: *Tensor, eps: f32) !void {
        _ = self;

        if (!std.math.isFinite(eps) or eps <= 0.0) return error.InvalidEpsilon;

        const shape = x.shape;

        if (shape.dims.len != 2) return error.ShapeMismatch;

        const batch_size = shape.dims[0];
        const feature_size = shape.dims[1];

        if (feature_size == 0) return;

        var b: usize = 0;
        while (b < batch_size) : (b += 1) {
            const start = b * feature_size;
            const end = start + feature_size;
            const row = x.data[start..end];

            var mean: f64 = 0.0;
            for (row) |v| {
                mean += @as(f64, v);
            }
            mean /= @as(f64, @floatFromInt(feature_size));

            var variance: f64 = 0.0;
            for (row) |v| {
                const diff = @as(f64, v) - mean;
                variance += diff * diff;
            }
            variance /= @as(f64, @floatFromInt(feature_size));

            const std_dev = std.math.sqrt(variance + @as(f64, eps));

            for (row) |*v| {
                v.* = @floatCast((@as(f64, v.*) - mean) / std_dev);
            }
        }
    }

    pub fn gradientCheck(self: *RSF, x: *Tensor, eps: f32) !f32 {
        if (!self.initialized) return error.NotInitialized;
        if (!std.math.isFinite(eps) or eps <= 0.0) return error.InvalidEpsilon;

        var y = try x.copy(self.allocator);
        defer y.deinit();

        try self.forward(&y);

        var grad = try self.backward(&y, x);
        defer grad.deinit();

        var total_error: f64 = 0.0;
        var count: usize = 0;

        var i: usize = 0;
        while (i < x.data.len) : (i += 1) {
            const orig = x.data[i];

            x.data[i] = orig + eps;
            var y_plus = try x.copy(self.allocator);
            defer y_plus.deinit();
            try self.forward(&y_plus);

            x.data[i] = orig - eps;
            var y_minus = try x.copy(self.allocator);
            defer y_minus.deinit();
            try self.forward(&y_minus);

            x.data[i] = orig;

            if (i < y_plus.data.len and i < y_minus.data.len) {
                const num_grad = (y_plus.data[i] - y_minus.data[i]) / (2.0 * eps);
                const ana_grad = if (i < grad.data.len) grad.data[i] else 0.0;
                total_error += @fabs(@as(f64, num_grad) - @as(f64, ana_grad));
                count += 1;
            }
        }

        if (count == 0) return 0.0;
        return @floatCast(total_error / @as(f64, @floatFromInt(count)));
    }
};

test "RSFLayer forward inverse" {
    const gpa = std.testing.allocator;

    var layer = try RSFLayer.init(gpa, 4);
    defer layer.deinit();

    const x_shape = [_]usize{ 2, 4 };
    var x1 = try Tensor.randomNormal(gpa, &x_shape, 0, 1, 42);
    defer x1.deinit();

    var x2 = try Tensor.randomNormal(gpa, &x_shape, 0, 1, 43);
    defer x2.deinit();

    var x1_orig = try x1.copy(gpa);
    defer x1_orig.deinit();

    var x2_orig = try x2.copy(gpa);
    defer x2_orig.deinit();

    try layer.forward(&x1, &x2);

    try layer.inverse(&x1, &x2);

    try std.testing.expect(try x1.isClose(&x1_orig, 1e-4, 1e-4));
    try std.testing.expect(try x2.isClose(&x2_orig, 1e-4, 1e-4));
}

test "RSF invertible" {
    const gpa = std.testing.allocator;

    var rsf = try RSF.init(gpa, 4, 3);
    defer rsf.deinit();

    const x_shape = [_]usize{ 5, 8 };
    var x = try Tensor.randomNormal(gpa, &x_shape, 0, 0.5, 45);
    defer x.deinit();

    try std.testing.expect(try rsf.invertibleCheck(&x, 1e-3));
}

test "RSF save load" {
    const gpa = std.testing.allocator;

    var rsf = try RSF.init(gpa, 4, 2);
    defer rsf.deinit();

    try rsf.save("test_rsf.bin");
    defer {
        std.fs.cwd().deleteFile("test_rsf.bin") catch {};
    }

    var rsf2 = try RSF.load(gpa, "test_rsf.bin");
    defer rsf2.deinit();

    try std.testing.expectEqual(rsf.num_layers, rsf2.num_layers);
    try std.testing.expectEqual(rsf.dim, rsf2.dim);
}
