import { afterEach, expect, test } from "bun:test";
import { cpSync, existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const packageRoot = resolve(import.meta.dir, "..");
const artifacts = ["WKDesignTokens+Generated.swift", "WkTokensGenerated.kt"];
const fixtures: string[] = [];

function fixture() {
  const root = mkdtempSync(join(tmpdir(), "wanikani-tokens-"));
  fixtures.push(root);
  const dir = join(root, "packages/design-tokens");
  cpSync(packageRoot, dir, { recursive: true });
  return { root, dir };
}

function run(dir: string, args: string[] = [], cwd = dir) {
  return Bun.spawnSync([process.execPath, join(dir, "scripts/build.ts"), ...args], {
    cwd,
    stdout: "pipe",
    stderr: "pipe",
  });
}

afterEach(() => {
  for (const dir of fixtures.splice(0)) rmSync(dir, { recursive: true, force: true });
});

test("build preserves both committed artifacts and only writes package outputs", () => {
  const { root, dir } = fixture();
  const expected = artifacts.map(name => readFileSync(join(dir, "dist", name), "utf8"));
  rmSync(join(dir, "dist"), { recursive: true });
  expect(run(dir).exitCode).toBe(0);
  artifacts.forEach((name, index) => {
    expect(readFileSync(join(dir, "dist", name), "utf8")).toBe(expected[index]);
  });
  expect(existsSync(join(root, "apps"))).toBe(false);
  expect(run(dir, ["--check"]).exitCode).toBe(0);
});

test("CLI resolves its package from the script location", () => {
  const { root, dir } = fixture();
  expect(run(dir, ["--check"], root).exitCode).toBe(0);
});

for (const name of artifacts) {
  test(`--check rejects stale ${name} without rewriting it`, () => {
    const { dir } = fixture();
    const path = join(dir, "dist", name);
    writeFileSync(path, "stale output\n");
    const result = run(dir, ["--check"]);
    expect(result.exitCode).not.toBe(0);
    expect(result.stderr.toString()).toContain(name);
    expect(readFileSync(path, "utf8")).toBe("stale output\n");
  });

  test(`--check rejects missing ${name} without creating it`, () => {
    const { dir } = fixture();
    const path = join(dir, "dist", name);
    rmSync(path);
    const result = run(dir, ["--check"]);
    expect(result.exitCode).not.toBe(0);
    expect(result.stderr.toString()).toContain(name);
    expect(existsSync(path)).toBe(false);
  });
}

test("a valid token change makes --check fail until build updates both languages", () => {
  const { dir } = fixture();
  const path = join(dir, "src/tokens.json");
  const tokens = JSON.parse(readFileSync(path, "utf8"));
  tokens.color.radical = "#FF0000";
  tokens.spacing.xs = 6;
  writeFileSync(path, JSON.stringify(tokens));
  expect(run(dir, ["--check"]).exitCode).not.toBe(0);
  expect(run(dir).exitCode).toBe(0);
  expect(readFileSync(join(dir, "dist", artifacts[0]), "utf8")).toContain("radical = Color(red: 1.0000, green: 0.0000, blue: 0.0000)");
  expect(readFileSync(join(dir, "dist", artifacts[0]), "utf8")).toContain("xs: CGFloat = 6");
  expect(readFileSync(join(dir, "dist", artifacts[1]), "utf8")).toContain('RADICAL = "#FF0000"');
  expect(readFileSync(join(dir, "dist", artifacts[1]), "utf8")).toContain("XS = 6");
  expect(run(dir, ["--check"]).exitCode).toBe(0);
});

const invalidInputs: [string, (tokens: any) => unknown][] = [
  ["null root", () => null],
  ["missing group", tokens => { delete tokens.radius; return tokens; }],
  ["array group", tokens => { tokens.spacing = []; return tokens; }],
  ["missing token", tokens => { delete tokens.color.kanji; return tokens; }],
  ["unknown token", tokens => { tokens.color.unknown = "#123456"; return tokens; }],
  ["malformed color", tokens => { tokens.color.radical = "#ZZ0033"; return tokens; }],
  ["short color", tokens => { tokens.color.radical = "#123"; return tokens; }],
  ["non-string color", tokens => { tokens.color.radical = 123456; return tokens; }],
  ["negative dimension", tokens => { tokens.spacing.xs = -1; return tokens; }],
  ["string dimension", tokens => { tokens.radius.sm = "8"; return tokens; }],
  ["fractional dimension", tokens => { tokens.radius.sm = 1.5; return tokens; }],
  ["out-of-range dimension", tokens => { tokens.radius.sm = 2147483648; return tokens; }],
];

for (const [label, mutate] of invalidInputs) {
  test(`build rejects ${label} before changing outputs`, () => {
    const { dir } = fixture();
    const path = join(dir, "src/tokens.json");
    writeFileSync(path, JSON.stringify(mutate(JSON.parse(readFileSync(path, "utf8")))));
    const before = artifacts.map(name => readFileSync(join(dir, "dist", name), "utf8"));
    const result = run(dir);
    expect(result.exitCode).not.toBe(0);
    expect(result.stderr.toString()).toContain("Invalid tokens");
    artifacts.forEach((name, index) => {
      expect(readFileSync(join(dir, "dist", name), "utf8")).toBe(before[index]);
    });
  });
}

test("build rejects malformed JSON and non-finite numbers", () => {
  const { dir } = fixture();
  const path = join(dir, "src/tokens.json");
  const original = readFileSync(path, "utf8");
  for (const input of ["{", original.replace('"xs": 4', '"xs": 1e999')]) {
    writeFileSync(path, input);
    expect(run(dir).exitCode).not.toBe(0);
  }
});

test("unknown CLI arguments fail instead of generating files", () => {
  const { dir } = fixture();
  rmSync(join(dir, "dist"), { recursive: true });
  expect(run(dir, ["--chek"]).exitCode).not.toBe(0);
  expect(existsSync(join(dir, "dist"))).toBe(false);
});
