# frozen_string_literal: true

module Bad
  # The Bad Interpreter - where your code goes to suffer
  # Every operation is as slow as we can reasonably make it
  class Interpreter
    attr_reader :borrow_checker, :global_scope, :functions

    def initialize
      @borrow_checker = BorrowChecker.new
      @global_scope = Scope.new(depth: 0)
      @functions = {}
      @source_lines = []
      @start_time = nil

      setup_builtins
    end

    def run(source, filename = '<stdin>')
      @start_time = Time.now
      @source_lines = source.lines.map(&:chomp)

      # Lexing
      lexer = Lexer.new(source)
      tokens = lexer.tokenize

      # Parsing
      parser = Parser.new(tokens, source_lines: @source_lines)
      ast = parser.parse

      # Interpretation
      result = interpret(ast)

      # Print suffering metrics if we survived
      puts @borrow_checker.suffering_report if ENV['BAD_DEBUG']

      result
    end

    def interpret(node)
      case node
      when AST::Program
        interpret_program(node)
      when AST::FunctionDecl
        interpret_function_decl(node)
      when AST::VariableDecl
        interpret_variable_decl(node, @current_scope || @global_scope)
      when AST::YieldDefeat
        interpret_yield_defeat(node)
      when AST::ExpressionStatement
        interpret(node.expression)
      when AST::Block
        interpret_block(node)
      when AST::IntegerLiteral, AST::FloatLiteral, AST::StringLiteral, AST::BoolLiteral
        node.value
      when AST::Identifier
        interpret_identifier(node)
      when AST::BinaryOp
        interpret_binary_op(node)
      when AST::UnaryOp
        interpret_unary_op(node)
      when AST::FunctionCall
        interpret_function_call(node)
      when AST::MemberAccess
        interpret_member_access(node)
      when AST::BorrowExpr
        interpret_borrow_expr(node)
      when AST::Lambda
        interpret_lambda(node)
      when AST::MatchExpr
        interpret_match(node)
      when AST::RangeExpr
        interpret_range(node)
      when AST::TupleExpr
        interpret_tuple(node)
      when AST::Assignment
        interpret_assignment(node)
      when AST::DisappointmentExpr
        interpret_disappointment(node)
      when AST::MaybeExpr
        interpret_maybe(node)
      else
        raise RuntimeError.new("Unknown AST node: #{node.class}")
      end
    end

    private

    def interpret_program(node)
      result = nil

      node.declarations.each do |decl|
        result = interpret(decl)
      end

      # Look for main function and call it
      if @functions['main']
        result = call_function('main', [])
      end

      result
    end

    def interpret_function_decl(node)
      @functions[node.name] = node
      nil
    end

    def interpret_variable_decl(node, scope)
      value = interpret(node.value)

      @borrow_checker.register_owner(
        name: node.name,
        scope: scope,
        value: value,
        mutable: node.mutable
      )

      value
    end

    def interpret_yield_defeat(node)
      value = node.value ? interpret(node.value) : nil
      throw :yield_defeat, value
    end

    def interpret_block(node)
      child_scope = (@current_scope || @global_scope).child
      old_scope = @current_scope
      @current_scope = child_scope

      result = nil
      catch(:yield_defeat) do
        node.statements.each do |stmt|
          result = interpret(stmt)
        end
      end

      @borrow_checker.exit_scope(child_scope)
      @current_scope = old_scope

      result
    end

    def interpret_identifier(node)
      scope = @current_scope || @global_scope
      
      @borrow_checker.validate_read(
        name: node.name,
        scope: scope,
        line: node.line,
        column: node.column,
        source_line: source_line(node.line)
      )
    end

    def interpret_binary_op(node)
      left = interpret(node.left)
      right = interpret(node.right)

      case node.operator
      when :PLUS then left + right
      when :MINUS then left - right
      when :STAR then left * right
      when :SLASH then left / right
      when :PERCENT then left % right
      when :EQEQ then left == right
      when :NEQ then left != right
      when :LT then left < right
      when :GT then left > right
      when :LTE then left <= right
      when :GTE then left >= right
      when :AND then left && right
      when :OR then left || right
      else
        raise RuntimeError.new("Unknown operator: #{node.operator}")
      end
    end

    def interpret_unary_op(node)
      operand = interpret(node.operand)

      case node.operator
      when :NOT then !operand
      when :MINUS then -operand
      else
        raise RuntimeError.new("Unknown unary operator: #{node.operator}")
      end
    end

    def interpret_function_call(node)
      callee = node.callee

      # Handle method calls (e.g., range.map(...))
      if callee.is_a?(AST::MemberAccess) && !callee.namespace
        return interpret_method_call(callee.object, callee.member, node.arguments)
      end

      # Handle namespace calls (e.g., io::print(...))
      if callee.is_a?(AST::MemberAccess) && callee.namespace
        return call_namespaced_function(callee.object, callee.member, node.arguments)
      end

      # Regular function call
      func_name = case callee
                  when AST::Identifier then callee.name
                  when String then callee
                  else
                    raise RuntimeError.new("Invalid callee: #{callee.class}")
                  end

      arguments = node.arguments.map { |arg| interpret(arg) }
      call_function(func_name, arguments, node: node)
    end

    def call_function(name, arguments, node: nil)
      func = @functions[name]
      
      unless func
        # Check if it's a builtin
        return call_builtin(name, arguments) if respond_to?("builtin_#{name}", true)
        
        raise RuntimeError.new(
          "Undefined function '#{name}'",
          line: node&.line,
          column: node&.column
        )
      end

      # Build parameter specs for borrow checker
      param_specs = func.params.map do |param|
        { name: param.name, ownership: param.ownership }
      end

      # Validate the function call in the borrow checker
      # THIS IS THE SLOW PART - we traverse the entire lifetime graph
      scope = @current_scope || @global_scope
      @borrow_checker.validate_function_call(
        function_name: name,
        arguments: node&.arguments || [],
        param_specs: param_specs,
        scope: scope,
        line: node&.line,
        column: node&.column
      )

      # Create a new scope for the function
      func_scope = Scope.new(depth: scope.depth + 1)
      old_scope = @current_scope
      @current_scope = func_scope

      # Bind parameters
      func.params.each_with_index do |param, i|
        value = arguments[i]
        @borrow_checker.register_owner(
          name: param.name,
          scope: func_scope,
          value: value,
          mutable: param.mutable
        )
      end

      # Execute function body
      result = nil
      catch(:yield_defeat) do
        result = interpret(func.body)
      end

      @borrow_checker.exit_scope(func_scope)
      @current_scope = old_scope

      result
    end

    def interpret_method_call(receiver_ast, method_name, args)
      receiver = interpret(receiver_ast)
      arguments = args.map { |arg| interpret(arg) }

      case method_name
      when 'map'
        interpret_map(receiver, arguments.first)
      when 'filter'
        interpret_filter(receiver, arguments.first)
      when 'fold'
        interpret_fold(receiver, arguments[0], arguments[1])
      when 'to_str'
        receiver.to_s
      when 'to_int'
        receiver.to_i
      when 'len', 'length'
        receiver.respond_to?(:length) ? receiver.length : receiver.to_s.length
      else
        raise RuntimeError.new("Unknown method: #{method_name}")
      end
    end

    def interpret_map(collection, closure)
      unless closure.is_a?(Values::Closure)
        raise RuntimeError.new("map requires a closure")
      end

      collection = collection.to_a if collection.is_a?(Range)
      
      collection.map do |item|
        call_closure(closure, [item])
      end
    end

    def interpret_filter(collection, closure)
      unless closure.is_a?(Values::Closure)
        raise RuntimeError.new("filter requires a closure")
      end

      collection = collection.to_a if collection.is_a?(Range)
      
      collection.select do |item|
        call_closure(closure, [item])
      end
    end

    def interpret_fold(collection, initial, closure)
      unless closure.is_a?(Values::Closure)
        raise RuntimeError.new("fold requires a closure")
      end

      collection = collection.to_a if collection.is_a?(Range)
      
      collection.reduce(initial) do |acc, item|
        call_closure(closure, [acc, item])
      end
    end

    def call_closure(closure, arguments)
      closure_scope = closure.captured_scope.child
      old_scope = @current_scope
      @current_scope = closure_scope

      # Bind parameters
      closure.params.each_with_index do |param_name, i|
        @borrow_checker.register_owner(
          name: param_name,
          scope: closure_scope,
          value: arguments[i],
          mutable: false
        )
      end

      # Execute body
      result = if closure.body.is_a?(AST::Block)
                 interpret(closure.body)
               else
                 interpret(closure.body)
               end

      @borrow_checker.exit_scope(closure_scope)
      @current_scope = old_scope

      result
    end

    def call_namespaced_function(namespace_ast, func_name, args)
      namespace = case namespace_ast
                  when AST::Identifier then namespace_ast.name
                  when String then namespace_ast
                  else namespace_ast.to_s
                  end

      arguments = args.map { |arg| interpret(arg) }

      case namespace
      when 'io'
        case func_name
        when 'print'
          puts arguments.first
          nil
        when 'println'
          puts arguments.first
          nil
        when 'read_line'
          gets&.chomp
        else
          raise RuntimeError.new("Unknown io function: #{func_name}")
        end
      else
        raise RuntimeError.new("Unknown namespace: #{namespace}")
      end
    end

    def interpret_member_access(node)
      object = interpret(node.object)

      if node.namespace
        # This is for constructors like Disappointment::Fine
        # They're handled specially
        { namespace: object, variant: node.member }
      else
        # Regular member access
        case node.member
        when 'to_str' then object.to_s
        when 'to_int' then object.to_i
        when 'len', 'length' then object.length
        else
          raise RuntimeError.new("Unknown property: #{node.member}")
        end
      end
    end

    def interpret_borrow_expr(node)
      scope = @current_scope || @global_scope
      target_name = case node.target
                    when AST::Identifier then node.target.name
                    else raise RuntimeError.new("Can only borrow identifiers")
                    end

      if node.mutable
        @borrow_checker.borrow_mut(
          name: target_name,
          scope: scope,
          line: node.line,
          column: node.column,
          source_line: source_line(node.line)
        )
      else
        @borrow_checker.borrow(
          name: target_name,
          scope: scope,
          line: node.line,
          column: node.column,
          source_line: source_line(node.line)
        )
      end
    end

    def interpret_lambda(node)
      scope = @current_scope || @global_scope
      
      Values::Closure.new(
        params: node.params,
        body: node.body,
        captured_scope: scope,
        ast_node: node
      )
    end

    def interpret_match(node)
      scrutinee = interpret(node.scrutinee)
      scrutinee_type = Types::TypeInferer.infer(scrutinee)

      # Validate exhaustiveness for Disappointment and Maybe types
      @borrow_checker.validate_exhaustive_match(
        scrutinee_type: scrutinee_type,
        arms: node.arms,
        line: node.line,
        column: node.column,
        source_line: source_line(node.line)
      )

      # Find matching arm
      node.arms.each do |arm|
        bindings = pattern_match(arm.pattern, scrutinee)
        next unless bindings

        # Check guard if present
        if arm.guard
          scope = @current_scope || @global_scope
          guard_scope = scope.child
          old_scope = @current_scope
          @current_scope = guard_scope

          bindings.each do |name, value|
            @borrow_checker.register_owner(
              name: name,
              scope: guard_scope,
              value: value,
              mutable: false
            )
          end

          guard_result = interpret(arm.guard)
          @borrow_checker.exit_scope(guard_scope)
          @current_scope = old_scope

          next unless guard_result
        end

        # Execute arm body with bindings
        scope = @current_scope || @global_scope
        arm_scope = scope.child
        old_scope = @current_scope
        @current_scope = arm_scope

        bindings.each do |name, value|
          @borrow_checker.register_owner(
            name: name,
            scope: arm_scope,
            value: value,
            mutable: false
          )
        end

        result = if arm.body.is_a?(AST::Block)
                   interpret(arm.body)
                 else
                   interpret(arm.body)
                 end

        @borrow_checker.exit_scope(arm_scope)
        @current_scope = old_scope

        return result
      end

      raise NonExhaustivePatternError.new(
        "No pattern matched value: #{scrutinee.inspect}",
        line: node.line,
        column: node.column,
        source_line: source_line(node.line)
      )
    end

    def pattern_match(pattern, value)
      case pattern
      when AST::WildcardPattern
        {}  # Matches anything, binds nothing

      when AST::LiteralPattern
        literal_value = pattern.value.value
        literal_value == value ? {} : nil

      when AST::IdentifierPattern
        { pattern.name => value }

      when AST::TuplePattern
        return nil unless value.is_a?(Array) && value.length == pattern.elements.length
        
        bindings = {}
        pattern.elements.each_with_index do |elem_pattern, i|
          elem_bindings = pattern_match(elem_pattern, value[i])
          return nil unless elem_bindings
          bindings.merge!(elem_bindings)
        end
        bindings

      when AST::ConstructorPattern
        case pattern.type_name
        when 'Disappointment'
          return nil unless value.is_a?(Values::Disappointment)
          
          variant_matches = case pattern.variant
                            when 'Fine' then value.fine?
                            when 'Awful' then value.awful?
                            else false
                            end
          
          return nil unless variant_matches
          
          if pattern.inner_pattern
            pattern_match(pattern.inner_pattern, value.value)
          else
            {}
          end

        when 'Maybe'
          return nil unless value.is_a?(Values::Maybe)
          
          variant_matches = case pattern.variant
                            when 'Something' then value.something?
                            when 'Void' then value.void?
                            else false
                            end
          
          return nil unless variant_matches
          
          if pattern.inner_pattern && value.something?
            pattern_match(pattern.inner_pattern, value.value)
          else
            {}
          end

        else
          nil
        end

      else
        nil
      end
    end

    def interpret_range(node)
      start_val = interpret(node.start_expr)
      end_val = interpret(node.end_expr)
      
      if node.inclusive
        start_val..end_val
      else
        start_val...end_val
      end
    end

    def interpret_tuple(node)
      node.elements.map { |elem| interpret(elem) }
    end

    def interpret_assignment(node)
      scope = @current_scope || @global_scope
      target_name = node.target.name
      value = interpret(node.value)

      scope.assign(
        target_name,
        value,
        line: node.line,
        column: node.column,
        source_line: source_line(node.line)
      )

      value
    end

    def interpret_disappointment(node)
      value = interpret(node.value)
      Values::Disappointment.new(node.variant, value)
    end

    def interpret_maybe(node)
      if node.something?
        Values::Maybe.new(:something, interpret(node.value))
      else
        Values::Maybe.new(:void)
      end
    end

    def source_line(line_num)
      return nil unless line_num
      @source_lines[line_num - 1]
    end

    def setup_builtins
      # Register any builtin functions here
    end
  end
end

