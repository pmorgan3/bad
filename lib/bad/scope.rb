# frozen_string_literal: true

module Bad
  # Scope management for the Bad interpreter
  # Tracks variables, their ownership states, and nesting
  class Scope
    attr_reader :depth, :parent, :variables, :ownership_states

    def initialize(parent: nil, depth: 0)
      @parent = parent
      @depth = depth
      @variables = {}           # name => Value
      @ownership_states = {}    # name => OwnershipState
      @declared_here = Set.new  # Track which variables were declared in this scope
    end

    # Define a new variable in this scope
    def define(name, value, mutable: false)
      @variables[name] = value
      @declared_here << name
      
      @ownership_states[name] = Ownership::OwnershipState.new(
        name: name,
        value: value,
        mutable: mutable
      )
    end

    # Look up a variable, searching parent scopes
    def lookup(name)
      if @variables.key?(name)
        @variables[name]
      elsif @parent
        @parent.lookup(name)
      else
        nil
      end
    end

    # Get ownership state, searching parent scopes
    def ownership_for(name)
      if @ownership_states.key?(name)
        @ownership_states[name]
      elsif @parent
        @parent.ownership_for(name)
      else
        nil
      end
    end

    # Find which scope owns a variable
    def scope_owning(name)
      if @variables.key?(name)
        self
      elsif @parent
        @parent.scope_owning(name)
      else
        nil
      end
    end

    # Assign to an existing variable (must be mutable)
    def assign(name, value, line: nil, column: nil, source_line: nil)
      owning_scope = scope_owning(name)
      
      unless owning_scope
        raise RuntimeError.new(
          "Cannot assign to undefined variable '#{name}'",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      ownership = owning_scope.ownership_states[name]

      unless ownership.mutable?
        raise ImmutableAssignmentError.new(
          "Cannot assign to immutable variable '#{name}'\n" \
          "  hint: Consider using 'regret #{name} = ...' instead of 'let'",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership.moved?
        raise UseAfterMoveError.new(
          "Cannot assign to '#{name}' - value was moved" \
          "#{ownership.move_location ? " at #{ownership.move_location}" : ''}",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership.borrowed?
        raise BorrowError.new(
          "Cannot assign to '#{name}' while it is borrowed",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership.mutably_borrowed?
        raise UseWhileMutablyBorrowedError.new(
          "Cannot assign to '#{name}' while it is mutably borrowed",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      owning_scope.variables[name] = value
      ownership.value = value
    end

    # Read a variable (checks ownership)
    def read(name, line: nil, column: nil, source_line: nil)
      value = lookup(name)
      
      unless value
        raise RuntimeError.new(
          "Undefined variable '#{name}'",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      ownership = ownership_for(name)

      if ownership&.moved?
        raise UseAfterMoveError.new(
          "Cannot use '#{name}' - value was moved" \
          "#{ownership.move_location ? " at #{ownership.move_location}" : ''}\n" \
          "  hint: Values in Bad can only be used once unless borrowed with &",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership&.mutably_borrowed?
        raise UseWhileMutablyBorrowedError.new(
          "Cannot use '#{name}' while it is mutably borrowed by '#{ownership.mutable_borrow}'",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      value
    end

    # Move a value (transfers ownership)
    def move(name, destination: nil, line: nil, column: nil, source_line: nil)
      value = read(name, line: line, column: column, source_line: source_line)
      ownership = ownership_for(name)
      
      if ownership
        if ownership.borrowed?
          raise BorrowError.new(
            "Cannot move '#{name}' while it has active borrows",
            line: line,
            column: column,
            source_line: source_line
          )
        end

        location = line ? "line #{line}" : nil
        ownership.move!(location: location)
      end

      value
    end

    # Create an immutable borrow
    def borrow(name, line: nil, column: nil, source_line: nil)
      value = read(name, line: line, column: column, source_line: source_line)
      ownership = ownership_for(name)

      if ownership&.mutably_borrowed?
        raise MutableBorrowWhileBorrowedError.new(
          "Cannot borrow '#{name}' - it is already mutably borrowed",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      borrower_id = "borrow_#{object_id}_#{rand(10000)}"
      ownership&.add_immutable_borrow(borrower_id)

      Values::Reference.new(name, mutable: false)
    end

    # Create a mutable borrow
    def borrow_mut(name, line: nil, column: nil, source_line: nil)
      ownership = ownership_for(name)

      unless ownership&.mutable?
        raise BorrowError.new(
          "Cannot mutably borrow immutable variable '#{name}'\n" \
          "  hint: Use 'regret' instead of 'let' for mutable variables",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership.moved?
        raise UseAfterMoveError.new(
          "Cannot borrow '#{name}' - value was moved",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership.borrowed?
        raise MutableBorrowWhileBorrowedError.new(
          "Cannot mutably borrow '#{name}' - it is already borrowed immutably",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      if ownership.mutably_borrowed?
        raise MutableBorrowWhileBorrowedError.new(
          "Cannot mutably borrow '#{name}' - it is already mutably borrowed",
          line: line,
          column: column,
          source_line: source_line
        )
      end

      borrower_id = "mut_borrow_#{object_id}_#{rand(10000)}"
      ownership.set_mutable_borrow(borrower_id)

      # Read after we've set up the borrow
      read(name, line: line, column: column, source_line: source_line)

      Values::Reference.new(name, mutable: true)
    end

    # Release all borrows for a variable
    def release_borrows(name)
      ownership = ownership_for(name)
      return unless ownership

      ownership.immutable_borrows.clear
      ownership.clear_mutable_borrow
    end

    # Create a child scope
    def child
      Scope.new(parent: self, depth: @depth + 1)
    end

    # Get all variable names visible from this scope
    def all_variables
      vars = @variables.keys
      vars += @parent.all_variables if @parent
      vars.uniq
    end

    # Debug output
    def to_s
      output = ["Scope (depth: #{@depth}):"]
      
      @variables.each do |name, value|
        ownership = @ownership_states[name]
        output << "  #{name}: #{value.inspect}"
        output << "    ownership: #{ownership}" if ownership
      end
      
      if @parent
        output << "  -- parent --"
        output << @parent.to_s.lines.map { |l| "  #{l}" }.join
      end
      
      output.join("\n")
    end
  end
end

