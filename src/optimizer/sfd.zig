const std = @import("std");
const Allocator = std.mem.Allocator;
const Tensor = @import("../core/tensor.zig").Tensor;

pub const LossFn = *const fn (params: *const Tensor, context: ?*anyopaque) anyerror!f32;

pub const SFDConfig = struct {
    beta1: f32 = 0.9,
    beta2: f32 = 0.999,
    eps: f32 = 1e-8,
    clip_threshold: f32 = 1.0,
    fisher_max: f32 = 1e6,
    warmup_steps: usize = 10,
    finite_diff_eps: f32 = 1e-5,
    second_order_eps: f32 = 1e-4,
};

pub const SFD = struct {
    fisher_diag: Tensor,
    momentum_buffer: Tensor,
    velocity_buffer: Tensor,
    beta1: f32,
    beta2: f32,
    eps: f32,
    clip_threshold: f32,
    fisher_max: f32,
    warmup_steps: usize,
    step_count: usize,
    allocator: Allocator,
    param_size: usize,
    initialized: bool,

    pub fn init(allocator: Allocator, param_size: usize) !SFD {
        return initWithConfig(allocator, param_size, .{});
    }

    pub fn initWithConfig(allocator: Allocator, param_size: usize, config: SFDConfig) !SFD {
        if (param_size == 0) return error.InvalidParamSize;
        if (config.beta1 <= 0.0 or config.beta1 >= 1.0) return error.InvalidBeta1;
        if (config.beta2 <= 0.0 or config.beta2 >= 1.0) return error.InvalidBeta2;
        if (config.eps <= 0.0) return error.InvalidEpsilon;
        if (config.clip_threshold <= 0.0) return error.InvalidClipThreshold;

        const shape = [_]usize{param_size};

        var diag = try Tensor.init(allocator, &shape);
        errdefer diag.deinit();
        try diag.fill(1.0);

        var momentum = try Tensor.init(allocator, &shape);
        errdefer momentum.deinit();
        try momentum.fill(0.0);

        var velocity = try Tensor.init(allocator, &shape);
        errdefer velocity.deinit();
        try velocity.fill(0.0);

        return SFD{
            .fisher_diag = diag,
            .momentum_buffer = momentum,
            .velocity_buffer = velocity,
            .beta1 = config.beta1,
            .beta2 = config.beta2,
            .eps = config.eps,
            .clip_threshold = config.clip_threshold,
            .fisher_max = config.fisher_max,
            .warmup_steps = config.warmup_steps,
            .step_count = 0,
            .allocator = allocator,
            .param_size = param_size,
            .initialized = true,
        };
    }

    pub fn deinit(self: *SFD) void {
        if (!self.initialized) return;
        self.fisher_diag.deinit();
        self.momentum_buffer.deinit();
        self.velocity_buffer.deinit();
        self.initialized = false;
    }

    pub fn update(self: *SFD, gradients: *const Tensor, params: *Tensor, lr: f32) !void {
        if (!self.initialized) return error.NotInitialized;
        if (!std.math.isFinite(lr) or lr < 0.0) return error.InvalidLearningRate;

        const grad_count = gradients.data.len;
        const param_count = params.data.len;

        if (grad_count != param_count) return error.ShapeMismatch;
        if (grad_count != self.param_size) return error.ShapeMismatch;

        self.step_count +|= 1;
        const step_f = @as(f32, @floatFromInt(self.step_count));

        const grad_data = gradients.data;
        const param_data = params.data;
        const momentum_data = self.momentum_buffer.data;
        const velocity_data = self.velocity_buffer.data;
        const fisher_data = self.fisher_diag.data;

        const warmup_steps_f = @as(f32, @floatFromInt(self.warmup_steps));
        const warmup_factor: f32 = if (self.step_count <= self.warmup_steps and self.warmup_steps > 0)
            step_f / warmup_steps_f
        else
            1.0;

        const beta1_power = std.math.pow(f32, self.beta1, step_f);
        const beta2_power = std.math.pow(f32, self.beta2, step_f);
        const m_correction = 1.0 - beta1_power;
        const v_correction = 1.0 - beta2_power;

        var i: usize = 0;
        while (i < self.param_size) : (i += 1) {
            const g = grad_data[i];

            if (!std.math.isFinite(g)) continue;

            momentum_data[i] = self.beta1 * momentum_data[i] + (1.0 - self.beta1) * g;
            velocity_data[i] = self.beta2 * velocity_data[i] + (1.0 - self.beta2) * g * g;

            var m_hat = momentum_data[i];
            var v_hat = velocity_data[i];

            if (m_correction > 1e-10) {
                m_hat = momentum_data[i] / m_correction;
            }
            if (v_correction > 1e-10) {
                v_hat = velocity_data[i] / v_correction;
            }

            const sqrt_v = std.math.sqrt(@max(0.0, v_hat));
            const adaptive_lr = lr * warmup_factor / (sqrt_v + self.eps);

            fisher_data[i] = self.beta2 * fisher_data[i] + (1.0 - self.beta2) * g * g;
            fisher_data[i] = @min(fisher_data[i], self.fisher_max);
            if (!std.math.isFinite(fisher_data[i])) {
                fisher_data[i] = 1.0;
            }

            const sqrt_fisher = std.math.sqrt(@max(0.0, fisher_data[i]));
            var update_val = m_hat * adaptive_lr / (sqrt_fisher + self.eps);

            update_val = std.math.clamp(update_val, -self.clip_threshold, self.clip_threshold);

            if (std.math.isFinite(update_val)) {
                param_data[i] -= update_val;
            }
        }
    }

    pub fn adaptiveLR(self: *const SFD, grad_norm: f32, param_norm: f32) f32 {
        if (!std.math.isFinite(grad_norm) or grad_norm < 0.0) return 1.0;
        if (!std.math.isFinite(param_norm) or param_norm < 0.0) return 1.0;

        const denom = param_norm + self.eps;
        const ratio = grad_norm / denom;
        const inner = ratio + self.eps;

        if (inner <= 0.0) return 1.0;

        const result = 1.0 / std.math.sqrt(inner);
        return if (std.math.isFinite(result)) result else 1.0;
    }

    pub fn spectralClip(self: *SFD, tensor: *Tensor, max_eig: f32) !void {
        if (!self.initialized) return error.NotInitialized;
        if (!std.math.isFinite(max_eig) or max_eig <= 0.0) return error.InvalidMaxEig;

        const current_max_ev = try tensor.spectralNorm(self.allocator, 100, 1e-6);
        if (!std.math.isFinite(current_max_ev) or current_max_ev <= 0.0) return;

        if (current_max_ev > max_eig) {
            const scale = std.math.sqrt(max_eig / current_max_ev);
            if (std.math.isFinite(scale) and scale > 0.0) {
                try tensor.mulScalar(scale);
            }
        }
    }

    pub fn accumulateFisher(self: *SFD, grads: []const Tensor) !void {
        if (!self.initialized) return error.NotInitialized;
        if (grads.len == 0) return;

        const fisher_data = self.fisher_diag.data;

        for (grads) |grad| {
            const g_data = grad.data;
            const count = @min(fisher_data.len, g_data.len);

            var j: usize = 0;
            while (j < count) : (j += 1) {
                const g = g_data[j];
                if (std.math.isFinite(g)) {
                    fisher_data[j] += g * g;
                    fisher_data[j] = @min(fisher_data[j], self.fisher_max);
                }
            }
        }
    }

    pub fn resetFisher(self: *SFD) void {
        if (!self.initialized) return;

        for (self.fisher_diag.data) |*val| {
            val.* = 1.0;
        }
    }

    pub fn diagonalHessian(self: *SFD, loss_fn: LossFn, params: []*Tensor, context: ?*anyopaque) !Tensor {
        if (!self.initialized) return error.NotInitialized;
        if (params.len == 0) return error.EmptyParams;

        const shape = [_]usize{params.len};
        var hess = try Tensor.init(self.allocator, &shape);
        errdefer hess.deinit();

        var i: usize = 0;
        while (i < params.len) : (i += 1) {
            var grad = try self.gradient(loss_fn, params[i], context);
            defer grad.deinit();

            var fisher_approx: f64 = 0.0;
            var valid_count: usize = 0;

            for (grad.data) |g| {
                if (std.math.isFinite(g)) {
                    fisher_approx += @as(f64, g) * @as(f64, g);
                    valid_count += 1;
                }
            }

            hess.data[i] = if (valid_count > 0)
                @floatCast(fisher_approx / @as(f64, @floatFromInt(valid_count)))
            else
                0.0;
        }

        return hess;
    }

    pub fn diagonalHessianSecondOrder(self: *SFD, loss_fn: LossFn, param: *Tensor, context: ?*anyopaque) !Tensor {
        if (!self.initialized) return error.NotInitialized;

        const eps: f32 = 1e-4;
        const eps_sq = eps * eps;

        const param_count = param.data.len;

        var hess = try Tensor.init(self.allocator, param.shape.dims);
        errdefer hess.deinit();

        var i: usize = 0;
        while (i < param_count) : (i += 1) {
            const orig = param.data[i];

            param.data[i] = orig;
            const loss_center = try loss_fn(param, context);

            param.data[i] = orig + eps;
            const loss_plus = try loss_fn(param, context);

            param.data[i] = orig - eps;
            const loss_minus = try loss_fn(param, context);

            param.data[i] = orig;

            const hess_val = (loss_plus - 2.0 * loss_center + loss_minus) / eps_sq;
            hess.data[i] = if (std.math.isFinite(hess_val)) hess_val else 0.0;
        }

        return hess;
    }

    pub fn gradient(self: *SFD, loss_fn: LossFn, param: *Tensor, context: ?*anyopaque) !Tensor {
        if (!self.initialized) return error.NotInitialized;

        const eps: f32 = 1e-5;
        const two_eps = 2.0 * eps;

        const param_count = param.data.len;

        var grad = try Tensor.init(self.allocator, param.shape.dims);
        errdefer grad.deinit();

        var i: usize = 0;
        while (i < param_count) : (i += 1) {
            const orig = param.data[i];

            param.data[i] = orig + eps;
            const loss_plus = try loss_fn(param, context);

            param.data[i] = orig - eps;
            const loss_minus = try loss_fn(param, context);

            param.data[i] = orig;

            const grad_val = (loss_plus - loss_minus) / two_eps;
            grad.data[i] = if (std.math.isFinite(grad_val)) grad_val else 0.0;
        }

        return grad;
    }

    pub fn gradientForward(self: *SFD, loss_fn: LossFn, param: *Tensor, context: ?*anyopaque) !Tensor {
        if (!self.initialized) return error.NotInitialized;

        const eps: f32 = 1e-5;

        const param_count = param.data.len;

        var grad = try Tensor.init(self.allocator, param.shape.dims);
        errdefer grad.deinit();

        const loss_center = try loss_fn(param, context);

        var i: usize = 0;
        while (i < param_count) : (i += 1) {
            const orig = param.data[i];

            param.data[i] = orig + eps;
            const loss_plus = try loss_fn(param, context);

            param.data[i] = orig;

            const grad_val = (loss_plus - loss_center) / eps;
            grad.data[i] = if (std.math.isFinite(grad_val)) grad_val else 0.0;
        }

        return grad;
    }

    pub fn ampSchedule(_: *const SFD, step: usize, warmup: usize, total: usize) f32 {
        if (warmup == 0) return 1.0;
        if (total <= warmup) return 1.0;

        if (step < warmup) {
            return @as(f32, @floatFromInt(step)) / @as(f32, @floatFromInt(warmup));
        }

        const progress_num = step - warmup;
        const progress_denom = total - warmup;

        if (progress_denom == 0) return 0.5;

        var progress = @as(f32, @floatFromInt(progress_num)) / @as(f32, @floatFromInt(progress_denom));
        progress = @min(progress, 1.0);

        return 0.5 * (1.0 + std.math.cos(std.math.pi * progress));
    }

    pub fn clipGradNorm(self: *SFD, grads: []*Tensor, max_norm: f32) f32 {
        if (!std.math.isFinite(max_norm) or max_norm <= 0.0) return 0.0;

        var total_norm_sq: f64 = 0.0;

        for (grads) |grad| {
            const norm = grad.normL2();
            if (std.math.isFinite(norm)) {
                total_norm_sq += @as(f64, norm) * @as(f64, norm);
            }
        }

        const total_norm: f32 = @floatCast(std.math.sqrt(total_norm_sq));

        if (total_norm > max_norm) {
            const scale = max_norm / (total_norm + self.eps);
            if (std.math.isFinite(scale) and scale > 0.0) {
                for (grads) |grad| {
                    grad.mulScalar(scale) catch {};
                }
            }
        }

        return total_norm;
    }

    pub fn saveState(self: *const SFD, path: []const u8) !void {
        if (!self.initialized) return error.NotInitialized;

        var file = try std.fs.cwd().createFile(path, .{ .mode = 0o600 });
        defer file.close();

        var buffered = std.io.bufferedWriter(file.writer());
        var writer = buffered.writer();

        try self.fisher_diag.save(writer);
        try self.momentum_buffer.save(writer);
        try self.velocity_buffer.save(writer);

        try writer.writeInt(u32, @as(u32, @bitCast(self.beta1)), .Little);
        try writer.writeInt(u32, @as(u32, @bitCast(self.beta2)), .Little);
        try writer.writeInt(u32, @as(u32, @bitCast(self.eps)), .Little);
        try writer.writeInt(u32, @as(u32, @bitCast(self.clip_threshold)), .Little);
        try writer.writeInt(u64, @as(u64, self.step_count), .Little);

        try buffered.flush();
    }

    pub fn loadState(self: *SFD, path: []const u8) !void {
        if (!self.initialized) return error.NotInitialized;

        const file = try std.fs.cwd().openFile(path, .{ .mode = .read_only });
        defer file.close();

        var reader = file.reader();

        self.fisher_diag.deinit();
        self.fisher_diag = try Tensor.load(self.allocator, reader);

        self.momentum_buffer.deinit();
        self.momentum_buffer = try Tensor.load(self.allocator, reader);

        self.velocity_buffer.deinit();
        self.velocity_buffer = try Tensor.load(self.allocator, reader);

        const beta1_bits = try reader.readInt(u32, .Little);
        self.beta1 = @as(f32, @bitCast(beta1_bits));

        const beta2_bits = try reader.readInt(u32, .Little);
        self.beta2 = @as(f32, @bitCast(beta2_bits));

        const eps_bits = try reader.readInt(u32, .Little);
        self.eps = @as(f32, @bitCast(eps_bits));

        const clip_bits = try reader.readInt(u32, .Little);
        self.clip_threshold = @as(f32, @bitCast(clip_bits));

        self.step_count = @truncate(try reader.readInt(u64, .Little));
    }

    pub fn warmStart(self: *SFD, prev_diag: *const Tensor) void {
        if (!self.initialized) return;

        const fisher_data = self.fisher_diag.data;
        const prev_data = prev_diag.data;
        const count = @min(fisher_data.len, prev_data.len);

        var i: usize = 0;
        while (i < count) : (i += 1) {
            const combined = (fisher_data[i] + prev_data[i]) * 0.5;
            fisher_data[i] = @min(combined, self.fisher_max);
        }
    }

    pub fn varianceReduction(self: *SFD, noise_grads: []const Tensor) !void {
        if (!self.initialized) return error.NotInitialized;
        if (noise_grads.len == 0) return error.EmptyGrads;

        const shape = self.fisher_diag.shape.dims;
        var avg_grad = try Tensor.zeros(self.allocator, shape);
        defer avg_grad.deinit();

        for (noise_grads) |ng| {
            const count = @min(avg_grad.data.len, ng.data.len);

            var j: usize = 0;
            while (j < count) : (j += 1) {
                const g = ng.data[j];
                if (std.math.isFinite(g)) {
                    avg_grad.data[j] += g * g;
                }
            }
        }

        const divisor = @as(f32, @floatFromInt(noise_grads.len));
        for (avg_grad.data) |*val| {
            val.* /= divisor;
        }

        const fisher_count = self.fisher_diag.data.len;
        const avg_count = avg_grad.data.len;

        var i: usize = 0;
        while (i < @min(fisher_count, avg_count)) : (i += 1) {
            self.fisher_diag.data[i] = @max(0.0, self.fisher_diag.data[i] - avg_grad.data[i]);
        }
    }
};

fn testQuadraticLoss(params: *const Tensor, context: ?*anyopaque) !f32 {
    _ = context;

    var loss: f64 = 0.0;
    for (params.data) |val| {
        if (std.math.isFinite(val)) {
            loss += @as(f64, val) * @as(f64, val);
        }
    }
    return @floatCast(loss);
}

test "SFD update" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 4);
    defer sfd.deinit();

    const shape = [_]usize{4};
    var grads = try Tensor.init(gpa, &shape);
    defer grads.deinit();

    grads.data[0] = 1.0;
    grads.data[1] = 2.0;
    grads.data[2] = 3.0;
    grads.data[3] = 4.0;

    var params = try Tensor.init(gpa, &shape);
    defer params.deinit();

    for (params.data) |*v| {
        v.* = 0.0;
    }

    try sfd.update(&grads, &params, 0.1);
    try std.testing.expect(params.data[0] < 0);
}

test "SFD adaptive LR" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 1);
    defer sfd.deinit();

    const lr = sfd.adaptiveLR(1.0, 1.0);
    try std.testing.expect(lr > 0.0);
    try std.testing.expect(std.math.isFinite(lr));
}

test "SFD clip grad norm" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 2);
    defer sfd.deinit();

    const shape = [_]usize{2};
    var g1 = try Tensor.init(gpa, &shape);
    defer g1.deinit();

    g1.data[0] = 10.0;
    g1.data[1] = 10.0;

    var g2 = try Tensor.init(gpa, &shape);
    defer g2.deinit();

    g2.data[0] = 0.0;
    g2.data[1] = 0.0;

    var grads = [_]*Tensor{ &g1, &g2 };
    const norm = sfd.clipGradNorm(&grads, 5.0);
    try std.testing.expect(norm > 0.0);
}

test "SFD AMP schedule" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 1);
    defer sfd.deinit();

    const sched = sfd.ampSchedule(500, 100, 1000);
    try std.testing.expect(sched >= 0.0 and sched <= 1.0);
}

test "SFD reset Fisher" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 3);
    defer sfd.deinit();

    sfd.fisher_diag.data[0] = 5.0;
    sfd.fisher_diag.data[1] = 10.0;
    sfd.fisher_diag.data[2] = 15.0;

    sfd.resetFisher();

    try std.testing.expectApproxEqAbs(@as(f32, 1.0), sfd.fisher_diag.data[0], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), sfd.fisher_diag.data[1], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), sfd.fisher_diag.data[2], 1e-5);
}

test "SFD warm start" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 2);
    defer sfd.deinit();

    const shape = [_]usize{2};
    var prev = try Tensor.init(gpa, &shape);
    defer prev.deinit();

    prev.data[0] = 2.0;
    prev.data[1] = 4.0;

    sfd.warmStart(&prev);

    try std.testing.expectApproxEqAbs(@as(f32, 1.5), sfd.fisher_diag.data[0], 1e-5);
    try std.testing.expectApproxEqAbs(@as(f32, 2.5), sfd.fisher_diag.data[1], 1e-5);
}

test "SFD gradient computation" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 3);
    defer sfd.deinit();

    const shape = [_]usize{3};
    var params = try Tensor.init(gpa, &shape);
    defer params.deinit();

    params.data[0] = 1.0;
    params.data[1] = 2.0;
    params.data[2] = 3.0;

    var grad = try sfd.gradient(testQuadraticLoss, &params, null);
    defer grad.deinit();

    try std.testing.expectApproxEqAbs(@as(f32, 2.0), grad.data[0], 1e-3);
    try std.testing.expectApproxEqAbs(@as(f32, 4.0), grad.data[1], 1e-3);
    try std.testing.expectApproxEqAbs(@as(f32, 6.0), grad.data[2], 1e-3);
}

test "SFD second-order Hessian" {
    const gpa = std.testing.allocator;
    var sfd = try SFD.init(gpa, 3);
    defer sfd.deinit();

    const shape = [_]usize{3};
    var params = try Tensor.init(gpa, &shape);
    defer params.deinit();

    params.data[0] = 1.0;
    params.data[1] = 2.0;
    params.data[2] = 3.0;

    var hess = try sfd.diagonalHessianSecondOrder(testQuadraticLoss, &params, null);
    defer hess.deinit();

    try std.testing.expectApproxEqAbs(@as(f32, 2.0), hess.data[0], 1e-2);
    try std.testing.expectApproxEqAbs(@as(f32, 2.0), hess.data[1], 1e-2);
    try std.testing.expectApproxEqAbs(@as(f32, 2.0), hess.data[2], 1e-2);
}

pub const SFDOptimizer = SFD;
