# frozen_string_literal: true

module Bad
  # The LifetimeGraph tracks relationships between references and their owners
  # It's traversed on EVERY function call because why would we optimize anything?
  #
  # This implements a simplified version of Rust's Non-Lexical Lifetimes (NLL)
  # but checked at runtime because we hate ourselves.
  class LifetimeGraph
    Node = Struct.new(:name, :lifetime, :scope_depth, :created_at, :type, keyword_init: true) do
      def owner?
        type == :owner
      end

      def reference?
        type == :reference
      end
    end

    Edge = Struct.new(:from, :to, :relationship, keyword_init: true) do
      def borrows?
        relationship == :borrows
      end

      def outlives?
        relationship == :outlives
      end
    end

    attr_reader :nodes, :edges

    def initialize
      @nodes = {}           # name => Node
      @edges = []           # Array of Edge
      @lifetime_scopes = {} # lifetime_name => scope_depth
      @traversal_count = 0  # For debugging/suffering metrics
    end

    # Register a new owner in the graph
    def register_owner(name:, scope_depth:, lifetime: nil)
      lifetime ||= generate_implicit_lifetime(scope_depth)
      
      @nodes[name] = Node.new(
        name: name,
        lifetime: lifetime,
        scope_depth: scope_depth,
        created_at: Time.now,
        type: :owner
      )

      @lifetime_scopes[lifetime] ||= scope_depth
    end

    # Register a reference (borrow) in the graph
    def register_reference(name:, target:, scope_depth:, lifetime: nil, mutable: false)
      target_node = @nodes[target]
      
      unless target_node
        raise LifetimeError.new(
          "Cannot create reference to unknown variable '#{target}'",
          line: nil,
          column: nil
        )
      end

      # Inherit lifetime from target if not specified
      lifetime ||= target_node.lifetime

      @nodes[name] = Node.new(
        name: name,
        lifetime: lifetime,
        scope_depth: scope_depth,
        created_at: Time.now,
        type: :reference
      )

      @edges << Edge.new(
        from: name,
        to: target,
        relationship: :borrows
      )
    end

    # Remove a variable from the graph (when it goes out of scope)
    def remove(name)
      @nodes.delete(name)
      @edges.reject! { |e| e.from == name || e.to == name }
    end

    # Remove all variables at or deeper than a scope level
    def cleanup_scope(depth)
      names_to_remove = @nodes.select { |_, node| node.scope_depth >= depth }.keys
      
      names_to_remove.each { |name| remove(name) }
    end

    # Validate that a reference can be created
    # Returns true if valid, raises LifetimeError otherwise
    def validate_borrow(target:, mutable:, borrower_scope:, line: nil, column: nil)
      @traversal_count += 1  # Track our suffering
      
      target_node = @nodes[target]
      
      unless target_node
        raise LifetimeError.new(
          "Cannot borrow '#{target}': variable not found in lifetime graph",
          line: line,
          column: column
        )
      end

      # Check if target is already mutably borrowed
      existing_mut_borrow = @edges.find do |e|
        e.to == target && e.borrows? && 
          @nodes[e.from]&.reference? &&
          @nodes.dig(e.from, :mutable)
      end

      if existing_mut_borrow && mutable
        raise MutableBorrowWhileBorrowedError.new(
          "Cannot borrow '#{target}' as mutable because it is already borrowed",
          line: line,
          column: column
        )
      end

      # Check if we're trying to mutably borrow something with existing borrows
      if mutable
        existing_borrows = @edges.select { |e| e.to == target && e.borrows? }
        unless existing_borrows.empty?
          raise MutableBorrowWhileBorrowedError.new(
            "Cannot borrow '#{target}' as mutable while it has #{existing_borrows.length} active borrow(s)",
            line: line,
            column: column
          )
        end
      end

      true
    end

    # Validate that a reference won't outlive its referent
    def validate_lifetime(reference:, target:, reference_scope:, line: nil, column: nil)
      @traversal_count += 1

      target_node = @nodes[target]
      return true unless target_node

      # Reference in inner scope borrowing from outer scope is OK
      # Reference in outer scope borrowing from inner scope is NOT OK
      if target_node.scope_depth > reference_scope
        raise ReferenceOutlivesOwnerError.new(
          "Reference '#{reference}' would outlive its target '#{target}' " \
          "(reference scope: #{reference_scope}, target scope: #{target_node.scope_depth})",
          line: line,
          column: column
        )
      end

      true
    end

    # Check if it's safe to use a variable
    def validate_access(name:, line: nil, column: nil)
      @traversal_count += 1

      node = @nodes[name]
      return true unless node&.owner?

      # Check for active mutable borrows
      mut_borrows = @edges.select do |e|
        e.to == name && e.borrows?
      end.select do |e|
        # Check if the borrower is still active and mutable
        borrower = @nodes[e.from]
        borrower&.reference?
      end

      # For now, just return true - full implementation would check more
      true
    end

    # Traverse the entire graph to validate all relationships
    # Called on EVERY function call because efficiency is not our goal
    def full_validation(line: nil, column: nil)
      @traversal_count += 1
      errors = []

      @edges.each do |edge|
        next unless edge.borrows?

        from_node = @nodes[edge.from]
        to_node = @nodes[edge.to]

        next unless from_node && to_node

        # Check lifetime relationship
        if to_node.scope_depth > from_node.scope_depth
          errors << "Reference '#{edge.from}' outlives target '#{edge.to}'"
        end
      end

      unless errors.empty?
        raise LifetimeError.new(
          "Lifetime validation failed:\n  #{errors.join("\n  ")}",
          line: line,
          column: column
        )
      end

      true
    end

    # For debugging the graph
    def to_s
      output = ["LifetimeGraph (#{@traversal_count} traversals):"]
      output << "  Nodes:"
      @nodes.each do |name, node|
        output << "    #{name}: #{node.type} @ depth #{node.scope_depth} (#{node.lifetime})"
      end
      output << "  Edges:"
      @edges.each do |edge|
        output << "    #{edge.from} --#{edge.relationship}--> #{edge.to}"
      end
      output.join("\n")
    end

    # Stats for bragging about how slow we are
    def stats
      {
        nodes: @nodes.size,
        edges: @edges.size,
        traversals: @traversal_count
      }
    end

    private

    def generate_implicit_lifetime(scope_depth)
      "'_scope_#{scope_depth}_#{@nodes.size}"
    end
  end
end

