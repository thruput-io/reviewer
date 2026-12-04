#!/usr/bin/env node
import { createInterface } from 'node:readline';

const timestamp = () => new Date().toISOString().slice(11, 19);

const truncate = (value, maxLength = 100) => {
  const oneLine = String(value ?? '').replace(/\s+/g, ' ').trim();
  return oneLine.length > maxLength ? `${oneLine.slice(0, maxLength - 1)}…` : oneLine;
};

const log = (message) => {
  process.stderr.write(`[${timestamp()}] ${message}\n`);
};

function formatToolStart(toolName, params = {}) {
  switch (toolName) {
    case 'run_command':
      return `▶ Running: ${truncate(params.CommandLine)}`;
    case 'invoke_subagent': {
      const model = params.Model || 'inherit';
      const role = params.Role || params.TypeName || 'subagent';
      return `▶ Spawning subagent: ${role} (model: ${model})`;
    }
    case 'schedule':
      return `⏱ Scheduled timer: ${params.DurationSeconds ?? '?'}s`;
    case 'read_file':
    case 'view_file':
      return `▶ Reading: ${truncate(params.Path || params.AbsolutePath)}`;
    case 'manage_subagents':
      return `⚙ manage_subagents (${params.Action || ''})`;
    default:
      return toolName ? `▶ ${toolName}` : null;
  }
}

function handleEvent(event) {
  if (event.event === 'init') {
    const id = (event.conversation_id || '').slice(0, 8);
    log(`Review started (conversation ${id})`);
    return;
  }

  if (event.event === 'step_update' && event.step_update) {
    const step = event.step_update;
    if (step.step_type !== 'tool') return;

    if (step.state === 'ACTIVE') {
      const message = formatToolStart(step.tool_name, step.tool_info?.parameters);
      if (message) log(message);
    } else if (step.state === 'DONE' && typeof step.duration_seconds === 'number') {
      if (step.tool_name === 'run_command' || step.duration_seconds >= 2) {
        log(`✓ ${step.tool_name} done (${step.duration_seconds.toFixed(1)}s)`);
      }
    }
    return;
  }

  if (event.event === 'result' && event.result) {
    const { duration_seconds: seconds, status = 'UNKNOWN', response } = event.result;
    const duration = typeof seconds === 'number' ? `${seconds.toFixed(1)}s` : '?';
    log(`✓ Review finished (${duration}, status: ${status})`);
    if (response) process.stdout.write(response);
  }
}

const rl = createInterface({ input: process.stdin, crlfDelay: Infinity });

rl.on('line', (line) => {
  if (!line.trim()) return;
  try {
    handleEvent(JSON.parse(line));
  } catch {
    log(line);
  }
});
