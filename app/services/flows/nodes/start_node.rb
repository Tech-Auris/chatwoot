class Flows::Nodes::StartNode < Flows::Nodes::BaseNode
  def enter
    continue('out')
  end
end
