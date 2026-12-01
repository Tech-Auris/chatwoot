import {
  BLOCK_TYPES,
  MAX_NODES,
  isNote,
  outputsFor,
  waitsFor,
} from './blockTypes';
import {
  ONCE_TYPES,
  OUTBOUND_TRIGGERS,
  invalidTriggerFields,
  runsOnce,
} from './forms/shared/validators';

// Front mirror of Flows::GraphValidator. Errors block publishing; warnings don't.

const issue = (level, code, extra = {}) => ({
  level,
  code,
  node_id: null,
  handle: null,
  field: null,
  kind: null,
  ...extra,
});

const buildAdjacency = (nodes, edges) => {
  const ids = new Set(nodes.map(node => node.id));
  const adjacency = new Map(nodes.map(node => [node.id, []]));
  edges.forEach(edge => {
    if (ids.has(edge.source) && ids.has(edge.target)) {
      adjacency.get(edge.source).push(edge.target);
    }
  });
  return adjacency;
};

// Tarjan's strongly connected components (iterative, so big graphs don't overflow the stack).
export const stronglyConnectedComponents = adjacency => {
  let index = 0;
  const indexes = new Map();
  const lowLinks = new Map();
  const onStack = new Set();
  const stack = [];
  const components = [];

  adjacency.forEach((_targets, root) => {
    if (indexes.has(root)) return;
    const work = [{ id: root, next: 0 }];
    indexes.set(root, index);
    lowLinks.set(root, index);
    index += 1;
    stack.push(root);
    onStack.add(root);

    while (work.length) {
      const frame = work[work.length - 1];
      const targets = adjacency.get(frame.id);
      if (frame.next < targets.length) {
        const target = targets[frame.next];
        frame.next += 1;
        if (!indexes.has(target)) {
          indexes.set(target, index);
          lowLinks.set(target, index);
          index += 1;
          stack.push(target);
          onStack.add(target);
          work.push({ id: target, next: 0 });
        } else if (onStack.has(target)) {
          lowLinks.set(
            frame.id,
            Math.min(lowLinks.get(frame.id), indexes.get(target))
          );
        }
      } else {
        work.pop();
        if (work.length) {
          const parent = work[work.length - 1].id;
          lowLinks.set(
            parent,
            Math.min(lowLinks.get(parent), lowLinks.get(frame.id))
          );
        }
        if (lowLinks.get(frame.id) === indexes.get(frame.id)) {
          const component = [];
          let member;
          do {
            member = stack.pop();
            onStack.delete(member);
            component.push(member);
          } while (member !== frame.id);
          components.push(component);
        }
      }
    }
  });

  return components;
};

const reachableFrom = (startId, adjacency) => {
  const seen = new Set();
  const queue = adjacency.has(startId) ? [startId] : [];
  while (queue.length) {
    const id = queue.shift();
    if (!seen.has(id)) {
      seen.add(id);
      queue.push(...adjacency.get(id));
    }
  }
  return seen;
};

const cycleIssues = (nodes, adjacency) => {
  const byId = new Map(nodes.map(node => [node.id, node]));
  return stronglyConnectedComponents(adjacency)
    .filter(
      component =>
        component.length > 1 ||
        adjacency.get(component[0]).includes(component[0])
    )
    .filter(component => component.every(id => !waitsFor(byId.get(id))))
    .map(component =>
      issue('error', 'cycle_without_wait', {
        node_id: component[component.length - 1],
        node_ids: component,
      })
    );
};

const edgeIssues = (nodes, edges) => {
  const connected = new Set(
    edges.map(edge => `${edge.source}:${edge.sourceHandle}`)
  );
  return nodes.flatMap(node =>
    outputsFor(node)
      .filter(output => !connected.has(`${node.id}:${output.handle}`))
      .filter(output => !output.optional || output.unconnectedWarning)
      .map(output =>
        output.optional
          ? issue('warning', output.unconnectedWarning, {
              node_id: node.id,
              handle: output.handle,
            })
          : issue('error', 'missing_edge', {
              node_id: node.id,
              handle: output.handle,
            })
      )
  );
};

// Parallel paths (one output to several blocks) only in a run without conversation: a run that
// talks to the patient follows one path.
const parallelIssues = edges => {
  const counts = new Map();
  edges.forEach(edge => {
    const key = `${edge.source}:${edge.sourceHandle}`;
    counts.set(key, (counts.get(key) || 0) + 1);
  });
  return [...counts.entries()]
    .filter(([, count]) => count > 1)
    .map(([key]) => {
      const [nodeId, handle] = key.split(':');
      return issue('error', 'parallel_paths', { node_id: nodeId, handle });
    });
};

const flowIssues = (nodes, edges, reachable, flow) => {
  const issues = [];
  const byId = new Map(nodes.map(node => [node.id, node]));

  nodes
    .filter(node => !['start', 'settings', 'sticky'].includes(node.type))
    .filter(node => !reachable.has(node.id))
    .forEach(node =>
      issues.push(issue('warning', 'unreachable', { node_id: node.id }))
    );

  // A run the patient did not start may be outside the WhatsApp 24 h window, so a first block
  // that writes and waits for the answer should be a template.
  if (OUTBOUND_TRIGGERS.includes(flow?.trigger?.type)) {
    const startNode = nodes.find(node => node.type === 'start');
    const firstEdge = edges.find(
      edge => edge.source === startNode?.id && edge.sourceHandle === 'out'
    );
    const firstNode = firstEdge && byId.get(firstEdge.target);
    if (['question', 'menu'].includes(firstNode?.type)) {
      issues.push(
        issue('warning', 'automation_without_template', {
          node_id: firstNode.id,
        })
      );
    }
  }

  return issues;
};

// `flow.trigger` is checked like the server does: its issues have no block, so they match the
// server's and are shown once.
const triggerIssues = flow =>
  flow?.trigger
    ? invalidTriggerFields(flow.trigger).map(field =>
        issue('error', 'invalid_trigger', { field })
      )
    : [];

/**
 * @param {{ nodes: Array, edges: Array }} graph
 * @param {{ flow?: Object, teams?: Array, agents?: Array, inboxes?: Array }} ctx
 * @returns {{ errors: Array, warnings: Array, issues: Array }}
 */
export const validateGraph = ({ nodes = [], edges = [] }, ctx = {}) => {
  const issues = [];
  const startNode = nodes.find(node => node.type === 'start');
  if (!startNode) issues.push(issue('error', 'missing_start'));
  if (nodes.filter(node => !isNote(node)).length > MAX_NODES) {
    issues.push(issue('error', 'too_many_nodes'));
  }
  issues.push(...triggerIssues(ctx.flow));

  const once = runsOnce(ctx.flow?.trigger);
  nodes.forEach(node => {
    if (once && !ONCE_TYPES.includes(node.type)) {
      issues.push(issue('error', 'needs_contact', { node_id: node.id }));
      return;
    }
    if (!once && node.type === 'audience') {
      issues.push(issue('error', 'needs_single_run', { node_id: node.id }));
      return;
    }
    const block = BLOCK_TYPES[node.type];
    if (block) issues.push(...block.validate(node, ctx));
  });

  const adjacency = buildAdjacency(nodes, edges);
  const reachable = startNode
    ? reachableFrom(startNode.id, adjacency)
    : new Set();

  issues.push(...edgeIssues(nodes, edges));
  if (!once) issues.push(...parallelIssues(edges));
  issues.push(...cycleIssues(nodes, adjacency));
  issues.push(...flowIssues(nodes, edges, reachable, ctx.flow));

  const errors = issues.filter(item => item.level === 'error');
  const warnings = issues.filter(item => item.level === 'warning');
  return { errors, warnings, issues: [...errors, ...warnings] };
};
