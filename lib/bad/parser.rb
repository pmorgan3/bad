# frozen_string_literal: true

module Bad
  # Recursive descent parser for the Bad programming language
  # Transforms tokens into an AST with deliberate inefficiency
  class Parser
    def initialize(tokens, source_lines: [])
      @tokens = tokens
      @source_lines = source_lines
      @pos = 0
    end

    def parse
      declarations = []

      until check(:EOF)
        skip_newlines
        break if check(:EOF)
        declarations << parse_declaration
        skip_newlines
      end

      AST::Program.new(
        declarations,
        line: 1,
        column: 1
      )
    end

    private

    # ============================================
    # TOKEN NAVIGATION
    # ============================================

    def current
      @tokens[@pos]
    end

    def peek(offset = 1)
      @tokens[@pos + offset]
    end

    def check(*types)
      types.include?(current.type)
    end

    def advance
      token = current
      @pos += 1 unless check(:EOF)
      token
    end

    def consume(type, message)
      if check(type)
        advance
      else
        error(message)
      end
    end

    def match(*types)
      if types.include?(current.type)
        advance
        true
      else
        false
      end
    end

    def skip_newlines
      advance while check(:NEWLINE)
    end

    def source_line(line_num)
      @source_lines[line_num - 1]&.chomp || ''
    end

    def error(message)
      raise UnexpectedTokenError.new(
        "#{message} (got #{current.type}: #{current.value.inspect})",
        line: current.line,
        column: current.column,
        source_line: source_line(current.line)
      )
    end

    # ============================================
    # DECLARATIONS
    # ============================================

    def parse_declaration
      skip_newlines
      
      case current.type
      when :FN_EVITABLE
        parse_function_declaration(pure: true)
      when :FN_MESSY
        parse_function_declaration(pure: false)
      when :LET, :REGRET
        parse_variable_declaration
      else
        parse_statement
      end
    end

    def parse_function_declaration(pure:)
      start_token = advance # fn_evitable or fn_messy

      # Parse optional lifetime parameters: fn_evitable<'a, 'b> name
      lifetime_params = []
      if match(:LT)
        loop do
          lifetime_params << consume(:LIFETIME, "Expected lifetime parameter").value
          break unless match(:COMMA)
        end
        consume(:GT, "Expected '>' after lifetime parameters")
      end

      name = consume(:IDENTIFIER, "Expected function name").value

      consume(:LPAREN, "Expected '(' after function name")
      params = parse_parameter_list
      consume(:RPAREN, "Expected ')' after parameters")

      # Return type
      return_type = nil
      if match(:ARROW)
        return_type = parse_type_annotation
      end

      consume(:LBRACE, "Expected '{' before function body")
      body = parse_block
      consume(:RBRACE, "Expected '}' after function body")

      AST::FunctionDecl.new(
        name: name,
        params: params,
        return_type: return_type,
        body: body,
        pure: pure,
        lifetime_params: lifetime_params,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_parameter_list
      params = []
      return params if check(:RPAREN)

      loop do
        params << parse_parameter
        break unless match(:COMMA)
      end

      params
    end

    def parse_parameter
      start_token = current
      
      # Check for borrowing: &x or &mut x
      ownership = :owned
      mutable = false
      
      if match(:AMPERSAND)
        ownership = :borrowed
        if match(:MUT)
          ownership = :borrowed_mut
          mutable = true
        end
      end

      # Optional lifetime annotation
      lifetime = nil
      if check(:LIFETIME)
        lifetime = advance.value
      end

      name = consume(:IDENTIFIER, "Expected parameter name").value

      consume(:COLON, "Expected ':' after parameter name")
      type = parse_type_annotation

      AST::Parameter.new(
        name: name,
        type: type,
        ownership: ownership,
        lifetime: lifetime,
        mutable: mutable,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_type_annotation
      start_token = current

      # Optional lifetime
      lifetime = nil
      if check(:LIFETIME)
        lifetime = advance.value
      end

      # Check for reference type
      if match(:AMPERSAND)
        is_mut = match(:MUT)
        inner_type = parse_type_annotation
        # Wrap in a reference type
        return AST::TypeAnnotation.new(
          name: is_mut ? '&mut' : '&',
          generics: [inner_type],
          lifetime: lifetime,
          line: start_token.line,
          column: start_token.column
        )
      end

      name = case current.type
             when :INT_TYPE then advance.value
             when :FLOAT_TYPE then advance.value
             when :BOOL_TYPE then advance.value
             when :STR_TYPE then advance.value
             when :DISAPPOINTMENT then advance.value
             when :MAYBE then advance.value
             when :IDENTIFIER then advance.value
             else
               error("Expected type name")
             end

      # Parse generic parameters: Disappointment<int, str>
      generics = []
      if match(:LT)
        loop do
          generics << parse_type_annotation
          break unless match(:COMMA)
        end
        consume(:GT, "Expected '>' after generic parameters")
      end

      AST::TypeAnnotation.new(
        name: name,
        generics: generics,
        lifetime: lifetime,
        line: start_token.line,
        column: start_token.column
      )
    end

    # ============================================
    # STATEMENTS
    # ============================================

    def parse_statement
      skip_newlines
      
      case current.type
      when :LET, :REGRET
        parse_variable_declaration
      when :YIELD_DEFEAT
        parse_yield_defeat
      when :MATCH
        AST::ExpressionStatement.new(
          expression: parse_match_expression,
          line: current.line,
          column: current.column
        )
      else
        parse_expression_statement
      end
    end

    def parse_variable_declaration
      start_token = advance # let or regret
      mutable = start_token.type == :REGRET

      name = consume(:IDENTIFIER, "Expected variable name").value

      # Optional type annotation
      type = nil
      if match(:COLON)
        type = parse_type_annotation
      end

      consume(:EQ, "Expected '=' after variable name")
      value = parse_expression

      # Optional semicolon
      match(:SEMICOLON)

      AST::VariableDecl.new(
        name: name,
        type: type,
        value: value,
        mutable: mutable,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_yield_defeat
      start_token = advance # yield_defeat

      value = nil
      unless check(:SEMICOLON) || check(:RBRACE) || check(:NEWLINE)
        value = parse_expression
      end

      match(:SEMICOLON)

      AST::YieldDefeat.new(
        value: value,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_expression_statement
      start_token = current
      expr = parse_expression
      match(:SEMICOLON)

      AST::ExpressionStatement.new(
        expression: expr,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_block
      statements = []
      skip_newlines

      until check(:RBRACE) || check(:EOF)
        statements << parse_statement
        skip_newlines
      end

      AST::Block.new(
        statements,
        line: current.line,
        column: current.column
      )
    end

    # ============================================
    # EXPRESSIONS (Precedence Climbing)
    # ============================================

    def parse_expression
      parse_assignment
    end

    def parse_assignment
      expr = parse_or

      if match(:EQ)
        value = parse_assignment
        
        unless expr.is_a?(AST::Identifier)
          error("Invalid assignment target")
        end

        return AST::Assignment.new(
          target: expr,
          value: value,
          line: expr.line,
          column: expr.column
        )
      end

      expr
    end

    def parse_or
      left = parse_and

      while match(:OR)
        operator = :OR
        right = parse_and
        left = AST::BinaryOp.new(
          left: left,
          operator: operator,
          right: right,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_and
      left = parse_equality

      while match(:AND)
        operator = :AND
        right = parse_equality
        left = AST::BinaryOp.new(
          left: left,
          operator: operator,
          right: right,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_equality
      left = parse_comparison

      while check(:EQEQ) || check(:NEQ)
        operator = advance.type
        right = parse_comparison
        left = AST::BinaryOp.new(
          left: left,
          operator: operator,
          right: right,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_comparison
      left = parse_range

      while check(:LT) || check(:GT) || check(:LTE) || check(:GTE)
        operator = advance.type
        right = parse_range
        left = AST::BinaryOp.new(
          left: left,
          operator: operator,
          right: right,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_range
      left = parse_additive

      if match(:DOTDOT)
        right = parse_additive
        return AST::RangeExpr.new(
          start_expr: left,
          end_expr: right,
          inclusive: false,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_additive
      left = parse_multiplicative

      while check(:PLUS) || check(:MINUS)
        operator = advance.type
        right = parse_multiplicative
        left = AST::BinaryOp.new(
          left: left,
          operator: operator,
          right: right,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_multiplicative
      left = parse_unary

      while check(:STAR) || check(:SLASH) || check(:PERCENT)
        operator = advance.type
        right = parse_unary
        left = AST::BinaryOp.new(
          left: left,
          operator: operator,
          right: right,
          line: left.line,
          column: left.column
        )
      end

      left
    end

    def parse_unary
      if check(:NOT) || check(:MINUS)
        operator = advance.type
        operand = parse_unary
        return AST::UnaryOp.new(
          operator: operator,
          operand: operand,
          line: operand.line,
          column: operand.column
        )
      end

      if check(:AMPERSAND)
        return parse_borrow_expression
      end

      parse_call
    end

    def parse_borrow_expression
      start_token = advance # &

      mutable = match(:MUT)
      target = parse_call

      AST::BorrowExpr.new(
        target: target,
        mutable: mutable,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_call
      expr = parse_primary

      loop do
        if match(:LPAREN)
          # Function call
          arguments = []
          unless check(:RPAREN)
            loop do
              arguments << parse_expression
              break unless match(:COMMA)
            end
          end
          consume(:RPAREN, "Expected ')' after arguments")

          expr = AST::FunctionCall.new(
            callee: expr,
            arguments: arguments,
            line: expr.line,
            column: expr.column
          )
        elsif match(:DOT)
          # Member access
          member = consume(:IDENTIFIER, "Expected property name after '.'").value
          expr = AST::MemberAccess.new(
            object: expr,
            member: member,
            namespace: false,
            line: expr.line,
            column: expr.column
          )
        elsif match(:DOUBLE_COLON)
          # Namespace access (Disappointment::Fine)
          member = consume(:IDENTIFIER, "Expected variant name after '::'").value
          expr = AST::MemberAccess.new(
            object: expr,
            member: member,
            namespace: true,
            line: expr.line,
            column: expr.column
          )
        else
          break
        end
      end

      expr
    end

    def parse_primary
      start_token = current

      case current.type
      when :INTEGER
        AST::IntegerLiteral.new(
          value: advance.value,
          line: start_token.line,
          column: start_token.column
        )

      when :FLOAT
        AST::FloatLiteral.new(
          value: advance.value,
          line: start_token.line,
          column: start_token.column
        )

      when :STRING
        AST::StringLiteral.new(
          value: advance.value,
          line: start_token.line,
          column: start_token.column
        )

      when :BOOL_TRUE
        advance
        AST::BoolLiteral.new(
          value: true,
          line: start_token.line,
          column: start_token.column
        )

      when :BOOL_FALSE
        advance
        AST::BoolLiteral.new(
          value: false,
          line: start_token.line,
          column: start_token.column
        )

      when :IDENTIFIER
        AST::Identifier.new(
          name: advance.value,
          line: start_token.line,
          column: start_token.column
        )

      when :DISAPPOINTMENT
        parse_disappointment_constructor

      when :MAYBE
        parse_maybe_constructor

      when :MATCH
        parse_match_expression

      when :PIPE
        parse_lambda

      when :LPAREN
        parse_grouped_or_tuple

      else
        error("Expected expression")
      end
    end

    def parse_disappointment_constructor
      start_token = advance # Disappointment
      consume(:DOUBLE_COLON, "Expected '::' after Disappointment")

      variant = case current.type
                when :FINE
                  advance
                  :fine
                when :AWFUL
                  advance
                  :awful
                else
                  # Could be a generic identifier
                  name = consume(:IDENTIFIER, "Expected 'Fine' or 'Awful'").value
                  name.downcase.to_sym
                end

      consume(:LPAREN, "Expected '(' after variant")
      value = parse_expression
      consume(:RPAREN, "Expected ')' after value")

      AST::DisappointmentExpr.new(
        variant: variant,
        value: value,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_maybe_constructor
      start_token = advance # Maybe
      consume(:DOUBLE_COLON, "Expected '::' after Maybe")

      case current.type
      when :SOMETHING
        advance
        consume(:LPAREN, "Expected '(' after Something")
        value = parse_expression
        consume(:RPAREN, "Expected ')' after value")
        
        AST::MaybeExpr.new(
          variant: :something,
          value: value,
          line: start_token.line,
          column: start_token.column
        )

      when :VOID
        advance
        AST::MaybeExpr.new(
          variant: :void,
          value: nil,
          line: start_token.line,
          column: start_token.column
        )

      else
        name = consume(:IDENTIFIER, "Expected 'Something' or 'Void'").value
        if name == 'Void'
          AST::MaybeExpr.new(
            variant: :void,
            value: nil,
            line: start_token.line,
            column: start_token.column
          )
        else
          error("Unknown Maybe variant: #{name}")
        end
      end
    end

    def parse_match_expression
      start_token = advance # match

      scrutinee = parse_expression

      consume(:LBRACE, "Expected '{' after match expression")
      skip_newlines

      arms = []
      until check(:RBRACE)
        arms << parse_match_arm
        skip_newlines
        match(:COMMA)
        skip_newlines
      end

      consume(:RBRACE, "Expected '}' to close match block")

      AST::MatchExpr.new(
        scrutinee: scrutinee,
        arms: arms,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_match_arm
      start_token = current
      pattern = parse_pattern

      # Optional guard: if condition
      guard = nil
      if check(:IDENTIFIER) && current.value == 'if'
        advance
        guard = parse_expression
      end

      consume(:FAT_ARROW, "Expected '=>' after pattern")
      skip_newlines

      # Body can be a block or single expression
      body = if check(:LBRACE)
               advance
               block = parse_block
               consume(:RBRACE, "Expected '}' after match arm body")
               block
             else
               parse_expression
             end

      AST::MatchArm.new(
        pattern: pattern,
        guard: guard,
        body: body,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_pattern
      start_token = current

      case current.type
      when :UNDERSCORE
        advance
        AST::WildcardPattern.new(
          line: start_token.line,
          column: start_token.column
        )

      when :INTEGER
        value = AST::IntegerLiteral.new(
          value: advance.value,
          line: start_token.line,
          column: start_token.column
        )
        AST::LiteralPattern.new(
          value: value,
          line: start_token.line,
          column: start_token.column
        )

      when :STRING
        value = AST::StringLiteral.new(
          value: advance.value,
          line: start_token.line,
          column: start_token.column
        )
        AST::LiteralPattern.new(
          value: value,
          line: start_token.line,
          column: start_token.column
        )

      when :BOOL_TRUE, :BOOL_FALSE
        value = AST::BoolLiteral.new(
          value: advance.type == :BOOL_TRUE,
          line: start_token.line,
          column: start_token.column
        )
        AST::LiteralPattern.new(
          value: value,
          line: start_token.line,
          column: start_token.column
        )

      when :DISAPPOINTMENT
        parse_constructor_pattern(:Disappointment)

      when :MAYBE
        parse_constructor_pattern(:Maybe)

      when :LPAREN
        parse_tuple_pattern

      when :IDENTIFIER
        AST::IdentifierPattern.new(
          name: advance.value,
          line: start_token.line,
          column: start_token.column
        )

      else
        error("Expected pattern")
      end
    end

    def parse_constructor_pattern(type_name)
      start_token = advance # Disappointment or Maybe
      consume(:DOUBLE_COLON, "Expected '::' after #{type_name}")

      variant = consume(:IDENTIFIER, "Expected variant name").value

      inner_pattern = nil
      if match(:LPAREN)
        inner_pattern = parse_pattern
        consume(:RPAREN, "Expected ')' after pattern")
      end

      AST::ConstructorPattern.new(
        type_name: type_name.to_s,
        variant: variant,
        inner_pattern: inner_pattern,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_tuple_pattern
      start_token = advance # (
      elements = []

      unless check(:RPAREN)
        loop do
          elements << parse_pattern
          break unless match(:COMMA)
        end
      end

      consume(:RPAREN, "Expected ')' after tuple pattern")

      AST::TuplePattern.new(
        elements: elements,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_lambda
      start_token = advance # |

      params = []
      unless check(:PIPE)
        loop do
          params << consume(:IDENTIFIER, "Expected parameter name").value
          break unless match(:COMMA)
        end
      end

      consume(:PIPE, "Expected '|' after lambda parameters")

      # Body can be a block or single expression
      body = if check(:LBRACE)
               advance
               block = parse_block
               consume(:RBRACE, "Expected '}' after lambda body")
               block
             else
               parse_expression
             end

      AST::Lambda.new(
        params: params,
        body: body,
        line: start_token.line,
        column: start_token.column
      )
    end

    def parse_grouped_or_tuple
      start_token = advance # (

      # Empty tuple
      if check(:RPAREN)
        advance
        return AST::TupleExpr.new(
          elements: [],
          line: start_token.line,
          column: start_token.column
        )
      end

      first = parse_expression

      # Check if it's a tuple
      if match(:COMMA)
        elements = [first]
        unless check(:RPAREN)
          loop do
            elements << parse_expression
            break unless match(:COMMA)
          end
        end
        consume(:RPAREN, "Expected ')' after tuple")
        
        return AST::TupleExpr.new(
          elements: elements,
          line: start_token.line,
          column: start_token.column
        )
      end

      # Just a grouped expression
      consume(:RPAREN, "Expected ')' after expression")
      first
    end
  end
end

