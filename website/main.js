// The opening ring, the three moments of a meeting, and the hint after a download.

const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;

const SCENES = {
  before: { time: "10:57 AM", title: "Ready", detail: "Notes start at 10:58 AM" },
  live: { time: "10:58 AM", title: "Granola is recording", detail: "Weekly check in" },
  alert: { time: "11:20 AM", title: "Ready", detail: "Notes start at 3:28 PM" },
};

const SHADER = `
precision highp float;
uniform vec2 size;
uniform float time, sweep, spark;
const float TAU = 6.2831853;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

void main() {
  float unit = min(size.x * 1.06, size.y * 0.92);
  vec2 p = (gl_FragCoord.xy - size * vec2(0.5, 0.485)) / unit;
  float r = length(p);
  // Clockwise from the top, 0 to 1, like a clock.
  float turn = fract(atan(p.x, p.y) / TAU);

  float end = 0.9 * sweep;
  float drawn = smoothstep(0.0, 0.05, turn) * (1.0 - smoothstep(end - 0.012, end, turn));
  // Light that spreads away from the ring fades out before the gap, so the gap has no hard edge.
  float glow = smoothstep(0.0, 0.16, turn) * (1.0 - smoothstep(end - 0.14, end, turn));
  float head = exp(-abs(turn - end) * 34.0) * step(turn, end) * (1.0 - sweep * 0.75);

  // The ring swells and thins as it goes round, drifting slowly.
  float wave = 0.5 + 0.5 * sin(turn * TAU * 1.5 - 1.1 + time * 0.22);
  float width = mix(0.010, 0.062, wave) * smoothstep(0.0, 0.3, turn);
  float d = r - 0.43;
  float grain = hash(gl_FragCoord.xy + floor(time * 12.0));

  float inner = smoothstep(-width * 1.5, 0.0, d) * (1.0 - smoothstep(0.0, 0.006, d));
  float outer = smoothstep(0.0, 0.004, d) * exp(-max(d, 0.0) / (width * 0.9 + 0.004));
  float red = pow(inner, 1.7);
  red *= mix(1.0, step(grain, red * 1.5 + 0.05), 0.55);
  float blue = outer * mix(1.0, step(grain, outer * 1.25), 0.65);

  vec3 color = vec3(1.0, 0.27, 0.27) * red * drawn;
  color += vec3(0.10, 0.27, 0.75) * blue * drawn * mix(glow, 1.0, exp(-max(d, 0.0) * 90.0)) * 0.75;
  color += vec3(1.0, 0.72, 0.62) * exp(-abs(d) * 230.0) * drawn * (0.35 + head * 2.0);
  color += vec3(1.0, 0.30, 0.26) * exp(-abs(d) * 9.0) * 0.10 * glow;

  // The last mark before the hour lights up when the hand arrives.
  float angle = 0.95 * TAU;
  float bead = length(p - 0.43 * vec2(sin(angle), cos(angle)));
  color += vec3(1.0, 0.42, 0.36) * (1.0 - smoothstep(0.012, 0.015, bead)) * spark;
  color += vec3(1.0, 0.30, 0.26) * exp(-bead * 26.0) * spark * (0.5 + 0.12 * sin(time * 2.0));

  color += (grain - 0.5) * 0.012;
  gl_FragColor = vec4(vec3(0.0275, 0.0314, 0.0392) + color, 1.0);
}`;

startRing(document.getElementById("ring"));
startScenes(document.querySelector(".desktop"), document.querySelectorAll("[data-go]"));

// The file takes a moment, so use it to show what to do next.
document.querySelector("[data-download]").addEventListener("click", () => {
  const install = document.getElementById("install");
  setTimeout(() => {
    install.scrollIntoView();
    install.classList.add("next");
  }, 500);
});

function startRing(canvas) {
  const gl = canvas.getContext("webgl", { antialias: false });
  if (!gl) return;
  const program = gl.createProgram();
  for (const [type, source] of [
    [gl.VERTEX_SHADER, "attribute vec2 at; void main() { gl_Position = vec4(at, 0.0, 1.0); }"],
    [gl.FRAGMENT_SHADER, SHADER],
  ]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    gl.attachShader(program, shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return;
  gl.useProgram(program);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0);
  gl.bindAttribLocation(program, 0, "at");
  gl.vertexAttribPointer(gl.getAttribLocation(program, "at"), 2, gl.FLOAT, false, 0, 0);
  const uniform = (name) => gl.getUniformLocation(program, name);
  const [size, time, sweep, spark] = ["size", "time", "sweep", "spark"].map(uniform);

  let start, frame, last = 0;
  const draw = (now) => {
    start ??= now;
    const seconds = calm ? 10 : (now - start) / 1000;
    const progress = Math.min(Math.max((seconds - 0.15) / 1.9, 0), 1);
    gl.uniform2f(size, canvas.width, canvas.height);
    gl.uniform1f(time, seconds);
    gl.uniform1f(sweep, 1 - (1 - progress) ** 4);
    gl.uniform1f(spark, Math.min(Math.max((seconds - 1.5) / 0.5, 0), 1));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };
  const loop = (now) => {
    frame = requestAnimationFrame(loop);
    // Full speed for the opening, then half speed to go easy on the battery.
    if (start !== undefined && now - start > 2600 && now - last < 32) return;
    last = now;
    draw(now);
  };

  new ResizeObserver(() => {
    const density = Math.min(devicePixelRatio, 2);
    canvas.width = canvas.clientWidth * density;
    canvas.height = canvas.clientHeight * density;
    gl.viewport(0, 0, canvas.width, canvas.height);
    draw(performance.now());
  }).observe(canvas);

  if (calm) return;
  new IntersectionObserver(([entry]) => {
    cancelAnimationFrame(frame);
    if (entry.isIntersecting) frame = requestAnimationFrame(loop);
  }).observe(canvas);
}

function startScenes(desktop, buttons) {
  const names = Object.keys(SCENES);
  let timer;
  const show = (name) => {
    const scene = SCENES[name];
    desktop.dataset.scene = name;
    desktop.querySelector("time").textContent = scene.time;
    desktop.querySelector("[data-title]").textContent = scene.title;
    desktop.querySelector("[data-detail]").textContent = scene.detail;
    for (const button of buttons) button.setAttribute("aria-pressed", button.dataset.go === name);
  };
  const stop = () => clearInterval(timer);
  for (const button of buttons) {
    button.addEventListener("click", () => {
      stop();
      show(button.dataset.go);
    });
  }
  if (calm) return;
  // Plays once when it comes into view, then leaves the choice to the visitor.
  new IntersectionObserver(([entry], observer) => {
    if (!entry.isIntersecting) return;
    observer.disconnect();
    let index = 0;
    timer = setInterval(() => {
      index += 1;
      show(names[index]);
      if (index === names.length - 1) stop();
    }, 2800);
  }, { threshold: 0.6 }).observe(desktop);
}
