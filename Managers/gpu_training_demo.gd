extends RefCounted

# RAMind is a fictional name for a real, small binary classifier.
# Full-batch gradient descent on a fixed synthetic two-dimensional XOR dataset.
# A bounded foreground session, one training batch in flight, with idle time.
# Independent classifiers have separate weights and scratch regions.
const TEST_MS: int = 20000
const SAMPLE_COUNT: int = 128
const PARAM_COUNT: int = 65 # 2 -> 16 tanh -> 1 sigmoid, with biases.
const STRIDE: int = 67 # parameters, BCE, correct flag.
const METRIC_OFFSET: int = SAMPLE_COUNT * STRIDE * 4
const MODEL_SCRATCH_BYTES: int = METRIC_OFFSET + 8
const MAX_MODELS: int = 1024 # Compatibility kernel limit.
const MAX_FUSED_MODELS: int = 4096 # Bounded benchmark for the optimized kernel.
const MAX_NORMAL_EPOCHS_PER_BATCH: int = 2
const MAX_EPOCHS_PER_BATCH: int = 8
const MAX_STRESS_EPOCHS_PER_BATCH: int = 8 # Match the fused shader limit.
const MAX_BUFFER_BYTES: int = 64 * 1024 * 1024
const SLOW_BATCH_MS: float = 250.0
const SHADER_SOURCE: String = """
#version 450
layout(local_size_x = 32, local_size_y = 1, local_size_z = 1) in;
layout(set = 0, binding = 0, std430) buffer Model { float w[]; } model;
layout(set = 0, binding = 1, std430) buffer Scratch { float v[]; } scratch;
layout(push_constant, std430) uniform Params { uvec4 mode; } params;
const uint N = 128u;
const uint P = 65u;
const uint S = 67u;
void main() {
    uint id = gl_GlobalInvocationID.x;
    uint replica = gl_GlobalInvocationID.y;
    uint wb = replica * P;
    uint sb = replica * (N*S + 2u);
    if (params.mode.x == 0u) {
        if (id >= N) return;
        float x = (float(id % 16u) + 0.5) / 8.0 - 1.0;
        float y = (float(id / 16u) + 0.5) / 4.0 - 1.0;
        float target = x * y < 0.0 ? 1.0 : 0.0;
        float hidden[16];
        float z = model.w[wb+64u];
        for (uint j = 0u; j < 16u; ++j) {
            uint k = j * 3u;
            hidden[j] = tanh(model.w[wb+k] * x + model.w[wb+k+1u] * y + model.w[wb+k+2u]);
            z += model.w[wb+48u+j] * hidden[j];
        }
        float p = 1.0 / (1.0 + exp(-clamp(z, -30.0, 30.0)));
        float d = p - target;
        uint b = sb + id * S;
        for (uint j = 0u; j < 16u; ++j) {
            uint k = j * 3u;
            float h = hidden[j];
            float dh = d * model.w[wb+48u+j] * (1.0 - h*h);
            scratch.v[b+k] = dh*x;
            scratch.v[b+k+1u] = dh*y;
            scratch.v[b+k+2u] = dh;
            scratch.v[b+48u+j] = d*h;
        }
        scratch.v[b+64u] = d;
        scratch.v[b+65u] = max(z, 0.0) - z*target + log(1.0+exp(-abs(z)));
        scratch.v[b+66u] = ((p >= 0.5) == (target > 0.5)) ? 1.0 : 0.0;
    } else {
        if (id >= S) return;
        float total = 0.0;
        for (uint i = 0u; i < N; ++i) total += scratch.v[sb+i*S+id];
        float mean = total / float(N);
        if (id < P) model.w[wb+id] -= 0.2 * mean;
        else scratch.v[sb+N*S+id-P] = mean;
    }
}
"""

# A workgroup owns a model. All examples use the same old weights; gradients
# are reduced before the next update. Intermediate activations stay on-chip.
const FUSED_SHARED_BYTES: int = 10248
const FUSED_SHADER_SOURCE: String = """
#version 450
layout(local_size_x = 128, local_size_y = 1, local_size_z = 1) in;
layout(set = 0, binding = 0, std430) buffer Model { float w[]; } model;
layout(set = 0, binding = 1, std430) buffer Metrics { float v[]; } metrics;
layout(push_constant, std430) uniform Params { uvec4 mode; } params;
const uint N = 128u;
const uint P = 65u;
shared float w[65];
shared float h[2048];
shared float delta[128];
shared float loss[128];
shared float correct[128];
shared float grad[65];
float sample_x(uint i) { return (float(i % 16u) + 0.5) / 8.0 - 1.0; }
float sample_y(uint i) { return (float(i / 16u) + 0.5) / 4.0 - 1.0; }
void main() {
    uint id = gl_LocalInvocationID.x;
    uint replica = gl_WorkGroupID.y;
    uint wb = replica * P;
    uint epochs = clamp(params.mode.x, 1u, 8u);
    if (id < P) w[id] = model.w[wb+id];
    barrier();
    float x = sample_x(id);
    float y = sample_y(id);
    float target = x*y < 0.0 ? 1.0 : 0.0;
    for (uint epoch = 0u; epoch < epochs; ++epoch) {
        float z = w[64];
        for (uint j = 0u; j < 16u; ++j) {
            uint k = j * 3u;
            float a = tanh(w[k]*x + w[k+1u]*y + w[k+2u]);
            h[j*N+id] = a;
            z += w[48u+j]*a;
        }
        float p = 1.0 / (1.0 + exp(-clamp(z, -30.0, 30.0)));
        delta[id] = p - target;
        if (epoch + 1u == epochs) {
            loss[id] = max(z, 0.0) - z*target + log(1.0+exp(-abs(z)));
            correct[id] = ((p >= 0.5) == (target > 0.5)) ? 1.0 : 0.0;
        }
        barrier();
        if (id < P) {
            float total = 0.0;
            if (id < 48u) {
                uint j = id / 3u;
                uint feature = id % 3u;
                float out_weight = w[48u+j];
                for (uint i = 0u; i < N; ++i) {
                    float a = h[j*N+i];
                    float dh = delta[i]*out_weight*(1.0-a*a);
                    float input_value = feature == 0u ? sample_x(i) : (feature == 1u ? sample_y(i) : 1.0);
                    total += dh*input_value;
                }
            } else if (id < 64u) {
                uint j = id - 48u;
                for (uint i = 0u; i < N; ++i) total += delta[i]*h[j*N+i];
            } else {
                for (uint i = 0u; i < N; ++i) total += delta[i];
            }
            grad[id] = total / float(N);
        } else if (epoch + 1u == epochs && id < 67u) {
            float total = 0.0;
            for (uint i = 0u; i < N; ++i) total += id == 65u ? loss[i] : correct[i];
            metrics.v[replica*2u+id-65u] = total / float(N);
        }
        // Every reader must finish before shared weights/activations are reused.
        barrier();
        if (id < P) w[id] -= 0.2 * grad[id];
        barrier();
    }
    if (id < P) model.w[wb+id] = w[id];
}
"""

var _thread: Thread
var _mutex := Mutex.new()
var _cancelled: bool = false
var _metrics: Dictionary = {"batches": 0, "loss": -1.0, "accuracy": -1.0, "models": 0, "model_steps": 0}

func start(intensity: int, stress_mode: bool = false) -> bool:
	if _thread != null or intensity <= 0:
		return false
	_mutex.lock()
	_cancelled = false
	_metrics = {"batches": 0, "loss": -1.0, "accuracy": -1.0, "models": 0, "model_steps": 0}
	_mutex.unlock()
	_thread = Thread.new()
	if _thread.start(_run.bind(clampi(intensity, 1, 100), Time.get_ticks_msec(), stress_mode)) != OK:
		_thread = null
		return false
	return true

func cancel() -> void:
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()

func _is_cancelled() -> bool:
	_mutex.lock()
	var result: bool = _cancelled
	_mutex.unlock()
	return result

func metrics() -> Dictionary:
	_mutex.lock()
	var snapshot: Dictionary = _metrics.duplicate()
	_mutex.unlock()
	return snapshot

func completed_batches() -> int:
	return int(metrics().get("batches", 0))

func finished() -> bool:
	return _thread != null and not _thread.is_alive()

func collect() -> Dictionary:
	if not finished():
		return {}
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	return result

func shutdown() -> void:
	cancel()
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

func _result(ok: bool, message: String) -> Dictionary:
	var result: Dictionary = metrics()
	result["ok"] = ok
	result["message"] = message
	return result

func _run(intensity: int, started_ms: int, stress_mode: bool = false) -> Dictionary:
	var rd: RenderingDevice = RenderingServer.create_local_rendering_device()
	if rd == null:
		return _result(false, "GPU compute unavailable on this renderer or driver.")
	var fused: bool = rd.limit_get(RenderingDevice.LIMIT_MAX_COMPUTE_WORKGROUP_INVOCATIONS) >= 128 and rd.limit_get(RenderingDevice.LIMIT_MAX_COMPUTE_WORKGROUP_SIZE_X) >= 128 and rd.limit_get(RenderingDevice.LIMIT_MAX_COMPUTE_SHARED_MEMORY_SIZE) >= FUSED_SHARED_BYTES
	var shader: RID = RID()
	var pipeline: RID = RID()
	# If the optimized kernel is not accepted by the driver, use the
	# existing two-pass implementation without changing the model or controls.
	for attempt in range(2):
		var source := RDShaderSource.new()
		source.source_compute = FUSED_SHADER_SOURCE if fused else SHADER_SOURCE
		var spirv: RDShaderSPIRV = rd.shader_compile_spirv_from_source(source)
		if spirv != null and spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE).is_empty():
			shader = rd.shader_create_from_spirv(spirv)
			if shader.is_valid():
				pipeline = rd.compute_pipeline_create(shader)
				if pipeline.is_valid():
					break
				rd.free_rid(shader)
				shader = RID()
		elif spirv != null:
			push_warning(spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE))
		if not fused:
			break
		fused = false
	if not pipeline.is_valid():
		_free_resources(rd, [shader])
		return _result(false, "GPU test failed to create resources.")
	var scratch_bytes: int = 8 if fused else MODEL_SCRATCH_BYTES
	var metric_offset: int = 0 if fused else METRIC_OFFSET
	var kernel_mode: String = "Shared-memory training" if fused else "Compatibility training"
	var profile_mode: String = "Stress mode" if stress_mode else "Normal mode"
	var normal_mode: bool = not stress_mode
	# Cap memory usage and respect the adapter's dispatch limit. The limit is
	# not an estimate of GPU utilization or of free VRAM.
	var device_name: String = rd.get_device_name()
	var dispatch_limit: int = rd.limit_get(RenderingDevice.LIMIT_MAX_COMPUTE_WORKGROUP_COUNT_Y)
	if dispatch_limit < 1:
		_free_resources(rd, [pipeline, shader])
		return _result(false, "GPU test failed to create resources.")
	var memory_cap: int = floori(float(MAX_BUFFER_BYTES) / float(scratch_bytes + PARAM_COUNT * 4))
	# The fused kernel needs far less global storage per model. Keep the
	# compatibility limit unchanged, and let the existing latency controller
	# choose how many independent models to train on the optimized kernel.
	var kernel_model_cap: int = 0
	if fused:
		kernel_model_cap = MAX_FUSED_MODELS * 2 if stress_mode else 512
	else:
		kernel_model_cap = MAX_MODELS if stress_mode else 128
	var cap_scale: float = 1.0
	var requested_cap: int = maxi(1, roundi(float(kernel_model_cap) * float(intensity) / 100.0 * cap_scale))
	var cap: int = mini(mini(requested_cap, dispatch_limit), memory_cap)
	var model: RID = RID()
	var scratch: RID = RID()
	# If resource creation fails, retry with a smaller bounded allocation.
	while cap > 0 and not _is_cancelled() and Time.get_ticks_msec() - started_ms < TEST_MS:
		var weights := PackedFloat32Array()
		weights.resize(PARAM_COUNT * cap)
		var rng := RandomNumberGenerator.new()
		rng.seed = 3000
		for replica in range(cap):
			for i in range(PARAM_COUNT):
				# Preserve the deterministic model-zero verification baseline.
				weights[replica * PARAM_COUNT + i] = (float((i * 73 + 19) % 101) / 100.0 - 0.5) * 1.2 if replica == 0 else rng.randf_range(-0.6, 0.6)
		model = rd.storage_buffer_create(PARAM_COUNT * cap * 4, weights.to_byte_array())
		if model.is_valid():
			scratch = rd.storage_buffer_create(scratch_bytes * cap)
		if model.is_valid() and scratch.is_valid():
			break
		if model.is_valid():
			rd.free_rid(model)
		if scratch.is_valid():
			rd.free_rid(scratch)
		model = RID()
		scratch = RID()
		cap = cap >> 1
	if not model.is_valid() or not scratch.is_valid():
		_free_resources(rd, [pipeline, model, scratch, shader])
		return _result(false, "RAMind training stopped." if _is_cancelled() else "GPU test failed to create resources.")
	var buffer_mib: float = float(cap * (scratch_bytes + PARAM_COUNT * 4)) / (1024.0 * 1024.0)
	var uniforms: Array[RDUniform] = []
	for binding in range(2):
		var uniform := RDUniform.new()
		uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		uniform.binding = binding
		uniform.add_id(model if binding == 0 else scratch)
		uniforms.append(uniform)
	var uniform_set: RID = rd.uniform_set_create(uniforms, shader, 0)
	if not uniform_set.is_valid():
		_free_resources(rd, [pipeline, model, scratch, shader])
		return _result(false, "GPU test failed to create resources.")
	var forward_mode: PackedByteArray = PackedInt32Array([0, 0, 0, 0]).to_byte_array()
	var update_mode: PackedByteArray = PackedInt32Array([1, 0, 0, 0]).to_byte_array()
	var batches: int = 0 # Completed epochs of model zero, not submissions.
	var epochs_per_batch: int = 1
	var last_epochs_per_batch: int = 0
	var last_batch_ms: float = 0.0
	var last_rate: float = 0.0
	var rate_started_us: int = Time.get_ticks_usec()
	var active_models: int = mini(cap, maxi(1, 128 if stress_mode else 1))
	var last_models: int = 0
	var model_steps: int = 0
	# Wall-clock submission latency, not a measured utilization percentage.
	var target_ms: float = lerpf(2.0, 8.0, float(intensity) / 100.0) if normal_mode else lerpf(3.0, 24.0, float(intensity) / 100.0)
	if stress_mode:
		target_ms += lerpf(3.0, 12.0, float(intensity) / 100.0)
	# Keep normal mode more conservative. Allow larger bounded packages only in the stress profile.
	if fused and stress_mode and intensity > 75:
		target_ms += lerpf(0.0, 8.0, float(intensity - 75) / 25.0)
	# Keep the existing pacing at low and medium intensity. At higher
	# settings allow a shorter foreground rest, never a zero-delay loop.
	var base_pause_ms: int = roundi(lerpf(180.0, 35.0, float(intensity) / 100.0)) if normal_mode else roundi(lerpf(100.0, 12.0, float(intensity) / 100.0))
	if normal_mode and intensity > 75:
		base_pause_ms = roundi(lerpf(71.25, 35.0, float(intensity - 75) / 25.0))
	elif intensity > 75:
		base_pause_ms = roundi(lerpf(34.0, 4.0, float(intensity - 75) / 25.0))
	if stress_mode and intensity > 60:
		base_pause_ms = roundi(lerpf(12.0, 1.0, float(intensity - 60) / 40.0))
	# A short, nonzero rest is used only for the explicitly selected high-intensity
	# optimized kernel; keep compatibility pacing and latency backoff unchanged.
	if fused and stress_mode and intensity > 90:
		base_pause_ms = roundi(lerpf(16.0, 2.0, float(intensity - 90) / 10.0))
	var last_pause_ms: int = base_pause_ms
	var cumulative_batch_us: int = 0
	var batch_time_share: float = 0.0
	var epoch_cap_limit: int = MAX_STRESS_EPOCHS_PER_BATCH if stress_mode else MAX_NORMAL_EPOCHS_PER_BATCH
	var epoch_cap: int = clampi(ceili(float(epoch_cap_limit) * float(intensity) / 100.0), 1, epoch_cap_limit)
	var fast_streak: int = 0
	var last_read_ms: int = -1000
	var last_loss: float = -1.0
	var last_accuracy: float = -1.0
	while not _is_cancelled() and Time.get_ticks_msec() - started_ms < TEST_MS:
		var batch_start_us: int = Time.get_ticks_usec()
		var list: int = rd.compute_list_begin()
		rd.compute_list_bind_compute_pipeline(list, pipeline)
		rd.compute_list_bind_uniform_set(list, uniform_set, 0)
		if fused:
			var epoch_mode: PackedByteArray = PackedInt32Array([epochs_per_batch, 0, 0, 0]).to_byte_array()
			rd.compute_list_set_push_constant(list, epoch_mode, epoch_mode.size())
			rd.compute_list_dispatch(list, 1, active_models, 1)
		else:
			# Compatibility kernel: explicit inter-dispatch barriers.
			for epoch_index in range(epochs_per_batch):
				rd.compute_list_set_push_constant(list, forward_mode, forward_mode.size())
				rd.compute_list_dispatch(list, 4, active_models, 1)
				rd.compute_list_add_barrier(list)
				rd.compute_list_set_push_constant(list, update_mode, update_mode.size())
				rd.compute_list_dispatch(list, 3, active_models, 1)
				if epoch_index + 1 < epochs_per_batch:
					rd.compute_list_add_barrier(list)
		rd.compute_list_end()
		rd.submit()
		rd.sync()
		var batch_elapsed_us: int = Time.get_ticks_usec() - batch_start_us
		var batch_ms: float = float(batch_elapsed_us) / 1000.0
		cumulative_batch_us += batch_elapsed_us
		batch_time_share = clampf(100.0 * float(cumulative_batch_us) / float(maxi(1, Time.get_ticks_usec() - rate_started_us)), 0.0, 100.0)
		# Give the desktop extra breathing room if a batch exceeds its target.
		last_pause_ms = maxi(base_pause_ms, ceili(maxf(0.0, batch_ms - target_ms)))
		# Normal training targets a bounded share of wall-clock batch time, not measured GPU load.
		if normal_mode:
			var duty: float = lerpf(0.02, 0.15, float(intensity) / 100.0)
			last_pause_ms = maxi(last_pause_ms, ceili(batch_ms * (1.0 / duty - 1.0)))
		batches += epochs_per_batch
		last_models = active_models
		last_epochs_per_batch = epochs_per_batch
		last_batch_ms = batch_ms
		model_steps += active_models * epochs_per_batch
		last_rate = float(model_steps) * 1000000.0 / float(maxi(1, Time.get_ticks_usec() - rate_started_us))
		# Stop if the driver becomes unusually slow; no further work is submitted.
		if batch_ms > SLOW_BATCH_MS:
			_free_resources(rd, [uniform_set, pipeline, model, scratch, shader])
			return _result(false, "GPU training stopped: slow response.")
		if batch_ms > target_ms * 1.3:
			if epochs_per_batch > 1:
				epochs_per_batch = maxi(1, floori(float(epochs_per_batch) * target_ms / batch_ms))
			else:
				active_models = maxi(1, floori(float(active_models) * target_ms / batch_ms))
			fast_streak = 0
		elif batch_ms < target_ms * 0.7:
			fast_streak += 1
			if fast_streak >= (2 if stress_mode else 3):
				if active_models < cap:
					active_models = mini(cap, maxi(active_models + 1, mini(active_models * 2, floori(float(active_models) * target_ms * 0.85 / maxf(batch_ms, 0.1)))))
				else:
					epochs_per_batch = mini(epoch_cap, epochs_per_batch + 1)
				fast_streak = 0
		else:
			fast_streak = 0
		if batches == 1 or Time.get_ticks_msec() - last_read_ms >= 250:
			var output: PackedByteArray = rd.buffer_get_data(scratch, metric_offset, 8)
			if output.size() != 8:
				_free_resources(rd, [uniform_set, pipeline, model, scratch, shader])
				return _result(false, "GPU calculation verification failed.")
			last_loss = output.decode_float(0)
			last_accuracy = output.decode_float(4)
			# The deterministic initial model is independently checked against the CPU.
			if not is_finite(last_loss) or not is_finite(last_accuracy) or last_loss < 0.0 or last_accuracy < 0.0 or last_accuracy > 1.0 or (batches == 1 and absf(last_loss - 0.70264328) > 0.005):
				_free_resources(rd, [uniform_set, pipeline, model, scratch, shader])
				return _result(false, "GPU calculation verification failed.")
			last_read_ms = Time.get_ticks_msec()
			_mutex.lock()
			_metrics = {"batches": batches, "loss": last_loss, "accuracy": last_accuracy, "models": last_models, "model_steps": model_steps, "epochs_per_batch": last_epochs_per_batch, "batch_ms": last_batch_ms, "steps_per_sec": last_rate, "device_name": device_name, "model_cap": cap, "buffer_mib": buffer_mib, "kernel_mode": kernel_mode, "profile_mode": profile_mode, "pause_ms": last_pause_ms, "batch_time_share": batch_time_share}
			_mutex.unlock()
		var pause_until_ms: int = Time.get_ticks_msec() + last_pause_ms
		while not _is_cancelled() and Time.get_ticks_msec() < pause_until_ms and Time.get_ticks_msec() - started_ms < TEST_MS:
			OS.delay_msec(mini(4, maxi(1, pause_until_ms - Time.get_ticks_msec())))
	# Final metrics describe the model immediately before its last gradient update.
	if batches > 0:
		var output: PackedByteArray = rd.buffer_get_data(scratch, metric_offset, 8)
		if output.size() == 8 and is_finite(output.decode_float(0)) and is_finite(output.decode_float(4)) and output.decode_float(0) >= 0.0 and output.decode_float(4) >= 0.0 and output.decode_float(4) <= 1.0:
			_mutex.lock()
			_metrics = {"batches": batches, "loss": output.decode_float(0), "accuracy": output.decode_float(4), "models": last_models, "model_steps": model_steps, "epochs_per_batch": last_epochs_per_batch, "batch_ms": last_batch_ms, "steps_per_sec": last_rate, "device_name": device_name, "model_cap": cap, "buffer_mib": buffer_mib, "kernel_mode": kernel_mode, "profile_mode": profile_mode, "pause_ms": last_pause_ms, "batch_time_share": batch_time_share}
			_mutex.unlock()
	_free_resources(rd, [uniform_set, pipeline, model, scratch, shader])
	if _is_cancelled():
		return _result(false, "RAMind training stopped.")
	if batches == 0:
		return _result(false, "GPU test could not start.")
	return _result(true, "RAMind training complete.")

func _free_resources(rd: RenderingDevice, resources: Array[RID]) -> void:
	for rid in resources:
		if rid.is_valid():
			rd.free_rid(rid)
	rd.free()
