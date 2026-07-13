#!/usr/bin/env node

"use strict";

/**
 * skill-sync — thin Node.js wrapper that spawns the bundled bash script.
 *
 * This file exists so that `npm install -g skill-sync` puts `skill-sync` on PATH.
 * It simply forwards all arguments to the bash implementation.
 */

const { spawn } = require("child_process");
const path = require("path");
const fs = require("fs");

// Find the bundled bash script (next to this JS file)
const scriptPath = path.join(__dirname, "skill-sync.sh");

if (!fs.existsSync(scriptPath)) {
  process.stderr.write("Error: bundled script not found at " + scriptPath + "\n");
  process.stderr.write("Run: bash scripts/bundle.sh\n");
  process.exit(1);
}

// Spawn bash with the script, forwarding all arguments
const child = spawn("bash", [scriptPath, ...process.argv.slice(2)], {
  stdio: "inherit",
  env: process.env,
});

child.on("close", (code) => {
  process.exit(code ?? 1);
});

child.on("error", (err) => {
  process.stderr.write("Error: " + err.message + "\n");
  process.exit(1);
});
