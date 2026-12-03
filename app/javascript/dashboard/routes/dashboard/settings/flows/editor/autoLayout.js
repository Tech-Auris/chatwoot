import dagre from '@dagrejs/dagre';

const DEFAULT_SIZE = { width: 256, height: 140 };
const RANK_GAP = 96;

/**
 * Left-to-right layout with dagre. `sizeOf(id)` returns the rendered node size.
 * The settings node has no edges, so it sits left of everything, level with the start node.
 * @returns {Object<string, {x: number, y: number}>} top-left positions by node id
 */
export const layoutGraph = (nodes, edges, sizeOf = () => DEFAULT_SIZE) => {
  const graph = new dagre.graphlib.Graph();
  graph.setGraph({ rankdir: 'LR', nodesep: 48, ranksep: RANK_GAP });
  graph.setDefaultEdgeLabel(() => ({}));

  const sizes = {};
  // Notes stay where they were put.
  const laidOut = nodes.filter(
    node => !['settings', 'sticky'].includes(node.type)
  );
  laidOut.forEach(node => {
    const size = sizeOf(node.id);
    sizes[node.id] = size?.width ? size : DEFAULT_SIZE;
    graph.setNode(node.id, { ...sizes[node.id] });
  });
  edges.forEach(edge => {
    if (graph.hasNode(edge.source) && graph.hasNode(edge.target)) {
      graph.setEdge(edge.source, edge.target);
    }
  });

  dagre.layout(graph);

  const positions = {};
  laidOut.forEach(node => {
    const { x, y } = graph.node(node.id);
    const { width, height } = sizes[node.id];
    positions[node.id] = { x: x - width / 2, y: y - height / 2 };
  });

  const settings = nodes.find(node => node.type === 'settings');
  const start = nodes.find(node => node.type === 'start');
  if (settings && start) {
    const size = sizeOf(settings.id);
    const width = size?.width || DEFAULT_SIZE.width;
    const minX = Math.min(...Object.values(positions).map(({ x }) => x));
    positions[settings.id] = {
      x: minX - width - RANK_GAP,
      y: positions[start.id].y,
    };
  }
  return positions;
};
