# frozen_string_literal: true

module Bad
  # The Runtime Borrow Checker - the heart of Bad's suffering
  # 
  # Unlike Rust's compile-time borrow checker, this one waits until runtime
  # to tell you about your mistakes. It's like having a backseat driver who
  # only speaks up after you've crashed.
  class BorrowChecker
    attr_reader :lifetime_graph, :borrow_tracker, :stats

    def initialize
      @lifetime_graph = LifetimeGraph.new
      @borrow_tracker = Ownership::BorrowTracker.new
      @stats = {
        moves: 0,
        borrows: 0,
        mut_borrows: 0,
        validations: 0,
        errors_caught: 0
      }
    end

    # Register a new owner in the system
    def register_owner(name:, scope:, value:, mutable: false)
      @lifetime_graph.register_owner(
        name: name,
        scope_depth: scope.depth
      )
      
      scope.define(name, value, mutable: mutable)
    end

    # Move a value (transfer ownership)
    def move_value(name:, scope:, line: nil, column: nil, source_line: nil)
      @stats[:moves] += 1
      @stats[:validations] += 1

      # Check the lifetime graph first
      @lifetime_graph.validate_access(
        name: name,
        line: line,
        column: column
      )

      # Perform the move in the scope
      value = scope.move(
        name,
        line: line,
        column: column,
        source_line: source_line
      )

      # Update the lifetime graph
      @lifetime_graph.remove(name)

      value
    rescue Error => e
      @stats[:errors_caught] += 1
      raise
    end

    # Create an immutable borrow
    def borrow(name:, scope:, line: nil, column: nil, source_line: nil)
      @stats[:borrows] += 1
      @stats[:validations] += 1

      # Validate in lifetime graph
      @lifetime_graph.validate_borrow(
        target: name,
        mutable: false,
        borrower_scope: scope.depth,
        line: line,
        column: column
      )

      # Create the borrow
      reference = scope.borrow(
        name,
        line: line,
        column: column,
        source_line: source_line
      )

      # Track in borrow tracker
      borrow_id = @borrow_tracker.create_borrow(
        target: name,
        mutable: false,
        scope_depth: scope.depth
      )

      # Register the reference in lifetime graph
      ref_name = "__ref_#{borrow_id}"
      @lifetime_graph.register_reference(
        name: ref_name,
        target: name,
        scope_depth: scope.depth,
        mutable: false
      )

      reference
    rescue Error => e
      @stats[:errors_caught] += 1
      raise
    end

    # Create a mutable borrow
    def borrow_mut(name:, scope:, line: nil, column: nil, source_line: nil)
      @stats[:mut_borrows] += 1
      @stats[:validations] += 1

      # Validate in lifetime graph
      @lifetime_graph.validate_borrow(
        target: name,
        mutable: true,
        borrower_scope: scope.depth,
        line: line,
        column: column
      )

      # Create the mutable borrow
      reference = scope.borrow_mut(
        name,
        line: line,
        column: column,
        source_line: source_line
      )

      # Track in borrow tracker
      borrow_id = @borrow_tracker.create_borrow(
        target: name,
        mutable: true,
        scope_depth: scope.depth
      )

      # Register the reference in lifetime graph
      ref_name = "__mut_ref_#{borrow_id}"
      @lifetime_graph.register_reference(
        name: ref_name,
        target: name,
        scope_depth: scope.depth,
        mutable: true
      )

      reference
    rescue Error => e
      @stats[:errors_caught] += 1
      raise
    end

    # Validate a variable read
    def validate_read(name:, scope:, line: nil, column: nil, source_line: nil)
      @stats[:validations] += 1

      @lifetime_graph.validate_access(
        name: name,
        line: line,
        column: column
      )

      scope.read(name, line: line, column: column, source_line: source_line)
    rescue Error => e
      @stats[:errors_caught] += 1
      raise
    end

    # Validate function call (the expensive one!)
    # Traverses the entire lifetime graph because we have time
    def validate_function_call(function_name:, arguments:, param_specs:, scope:, line: nil, column: nil)
      @stats[:validations] += 1

      # FULL GRAPH TRAVERSAL - this is the "feature"
      @lifetime_graph.full_validation(line: line, column: column)

      # Validate each argument against its parameter spec
      arguments.each_with_index do |arg, i|
        param = param_specs[i]
        next unless param

        case param[:ownership]
        when :owned
          # Argument is moved - mark as invalid
          if arg.is_a?(AST::Identifier)
            move_value(
              name: arg.name,
              scope: scope,
              line: line,
              column: column
            )
          end

        when :borrowed
          # Immutable borrow - validate but don't move
          if arg.is_a?(AST::Identifier)
            @lifetime_graph.validate_borrow(
              target: arg.name,
              mutable: false,
              borrower_scope: scope.depth + 1,
              line: line,
              column: column
            )
          end

        when :borrowed_mut
          # Mutable borrow - stricter validation
          if arg.is_a?(AST::Identifier)
            @lifetime_graph.validate_borrow(
              target: arg.name,
              mutable: true,
              borrower_scope: scope.depth + 1,
              line: line,
              column: column
            )
          end
        end
      end
    rescue Error => e
      @stats[:errors_caught] += 1
      raise
    end

    # Cleanup when exiting a scope
    def exit_scope(scope)
      @borrow_tracker.release_borrows_at_depth(scope.depth)
      @lifetime_graph.cleanup_scope(scope.depth)
    end

    # Validate that a match expression is exhaustive
    def validate_exhaustive_match(scrutinee_type:, arms:, line: nil, column: nil, source_line: nil)
      @stats[:validations] += 1

      # Check for Disappointment type matching
      if scrutinee_type.is_a?(Types::DisappointmentType)
        has_fine = arms.any? { |arm| matches_variant?(arm.pattern, 'Fine') }
        has_awful = arms.any? { |arm| matches_variant?(arm.pattern, 'Awful') }
        has_wildcard = arms.any? { |arm| arm.pattern.is_a?(AST::WildcardPattern) }

        unless (has_fine && has_awful) || has_wildcard
          raise NonExhaustivePatternError.new(
            "Non-exhaustive match on Disappointment type\n" \
            "  Missing: #{[('Fine' unless has_fine), ('Awful' unless has_awful)].compact.join(', ')}\n" \
            "  hint: Add missing cases or use '_' wildcard",
            line: line,
            column: column,
            source_line: source_line
          )
        end
      end

      # Check for Maybe type matching
      if scrutinee_type.is_a?(Types::MaybeType)
        has_something = arms.any? { |arm| matches_variant?(arm.pattern, 'Something') }
        has_void = arms.any? { |arm| matches_variant?(arm.pattern, 'Void') }
        has_wildcard = arms.any? { |arm| arm.pattern.is_a?(AST::WildcardPattern) }

        unless (has_something && has_void) || has_wildcard
          raise NonExhaustivePatternError.new(
            "Non-exhaustive match on Maybe type\n" \
            "  Missing: #{[('Something' unless has_something), ('Void' unless has_void)].compact.join(', ')}",
            line: line,
            column: column,
            source_line: source_line
          )
        end
      end

      true
    end

    # Check for loops (they're banned!)
    def detect_loop(node, line: nil, column: nil, source_line: nil)
      if node.is_a?(AST::Identifier) && %w[for while loop].include?(node.name)
        raise LoopDetectedError.new(
          "Loops are forbidden in Bad.\n" \
          "  Use 'map', 'filter', or 'fold' instead.\n" \
          "  This is for your own good. (It isn't.)",
          line: line,
          column: column,
          source_line: source_line
        )
      end
    end

    # Statistics for the suffering metrics
    def suffering_report
      graph_stats = @lifetime_graph.stats
      
      [
        "╔═══════════════════════════════════════╗",
        "║      BAD INTERPRETER SUFFERING        ║",
        "║           METRICS REPORT              ║",
        "╠═══════════════════════════════════════╣",
        "║  Ownership Operations:                ║",
        "║    Moves:           #{@stats[:moves].to_s.rjust(10)}      ║",
        "║    Borrows:         #{@stats[:borrows].to_s.rjust(10)}      ║",
        "║    Mut Borrows:     #{@stats[:mut_borrows].to_s.rjust(10)}      ║",
        "║                                       ║",
        "║  Validation Stats:                    ║",
        "║    Total Checks:    #{@stats[:validations].to_s.rjust(10)}      ║",
        "║    Errors Caught:   #{@stats[:errors_caught].to_s.rjust(10)}      ║",
        "║                                       ║",
        "║  Lifetime Graph:                      ║",
        "║    Nodes:           #{graph_stats[:nodes].to_s.rjust(10)}      ║",
        "║    Edges:           #{graph_stats[:edges].to_s.rjust(10)}      ║",
        "║    Traversals:      #{graph_stats[:traversals].to_s.rjust(10)}      ║",
        "╚═══════════════════════════════════════╝"
      ].join("\n")
    end

    private

    def matches_variant?(pattern, variant_name)
      return false unless pattern.is_a?(AST::ConstructorPattern)
      pattern.variant == variant_name
    end
  end
end

