# frozen_string_literal: true

module Bad
  module AST
    # Base class for all AST nodes
    # Every node carries its position for those sweet, sweet error messages
    class Node
      attr_reader :line, :column

      def initialize(line:, column:)
        @line = line
        @column = column
      end

      def accept(visitor)
        visitor.visit(self)
      end
    end

    # ============================================
    # PROGRAM & DECLARATIONS
    # ============================================

    class Program < Node
      attr_reader :declarations

      def initialize(declarations, line:, column:)
        super(line: line, column: column)
        @declarations = declarations
      end
    end

    # Function declaration: fn_evitable or fn_messy
    class FunctionDecl < Node
      attr_reader :name, :params, :return_type, :body, :pure, :lifetime_params

      def initialize(name:, params:, return_type:, body:, pure:, lifetime_params: [], line:, column:)
        super(line: line, column: column)
        @name = name
        @params = params          # Array of Parameter nodes
        @return_type = return_type
        @body = body              # Block node
        @pure = pure              # true = fn_evitable, false = fn_messy
        @lifetime_params = lifetime_params  # Array of lifetime names like "'a", "'b"
      end

      def evitable?
        @pure
      end

      def messy?
        !@pure
      end
    end

    # Function parameter with type, ownership mode, and optional lifetime
    class Parameter < Node
      attr_reader :name, :type, :ownership, :lifetime, :mutable

      # ownership: :owned, :borrowed, :borrowed_mut
      def initialize(name:, type:, ownership: :owned, lifetime: nil, mutable: false, line:, column:)
        super(line: line, column: column)
        @name = name
        @type = type
        @ownership = ownership
        @lifetime = lifetime      # e.g., "'a"
        @mutable = mutable        # for &mut references
      end

      def borrowed?
        @ownership == :borrowed || @ownership == :borrowed_mut
      end
    end

    # ============================================
    # TYPES
    # ============================================

    class TypeAnnotation < Node
      attr_reader :name, :generics, :lifetime

      def initialize(name:, generics: [], lifetime: nil, line:, column:)
        super(line: line, column: column)
        @name = name              # "int", "str", "Disappointment", etc.
        @generics = generics      # For Disappointment<T, E>
        @lifetime = lifetime      # Optional lifetime annotation
      end
    end

    # ============================================
    # STATEMENTS
    # ============================================

    class Block < Node
      attr_reader :statements

      def initialize(statements, line:, column:)
        super(line: line, column: column)
        @statements = statements
      end

      # In Bad, the last expression in a block is the implicit return
      # (unless you yield_defeat earlier)
      def implicit_return
        @statements.last if @statements.last.is_a?(Expression)
      end
    end

    # Variable binding: let (immutable) or regret (mutable)
    class VariableDecl < Node
      attr_reader :name, :type, :value, :mutable

      def initialize(name:, type:, value:, mutable:, line:, column:)
        super(line: line, column: column)
        @name = name
        @type = type              # Optional TypeAnnotation
        @value = value            # Expression
        @mutable = mutable        # false = let, true = regret
      end

      def regrettable?
        @mutable
      end
    end

    # Explicit return: yield_defeat
    class YieldDefeat < Node
      attr_reader :value

      def initialize(value:, line:, column:)
        super(line: line, column: column)
        @value = value
      end
    end

    # Expression statement (expression as statement)
    class ExpressionStatement < Node
      attr_reader :expression

      def initialize(expression:, line:, column:)
        super(line: line, column: column)
        @expression = expression
      end
    end

    # ============================================
    # EXPRESSIONS
    # ============================================

    class Expression < Node
    end

    # Literals
    class IntegerLiteral < Expression
      attr_reader :value

      def initialize(value:, line:, column:)
        super(line: line, column: column)
        @value = value
      end
    end

    class FloatLiteral < Expression
      attr_reader :value

      def initialize(value:, line:, column:)
        super(line: line, column: column)
        @value = value
      end
    end

    class StringLiteral < Expression
      attr_reader :value

      def initialize(value:, line:, column:)
        super(line: line, column: column)
        @value = value
      end
    end

    class BoolLiteral < Expression
      attr_reader :value

      def initialize(value:, line:, column:)
        super(line: line, column: column)
        @value = value
      end
    end

    # Variable reference
    class Identifier < Expression
      attr_reader :name

      def initialize(name:, line:, column:)
        super(line: line, column: column)
        @name = name
      end
    end

    # Borrow expression: &x or &mut x
    class BorrowExpr < Expression
      attr_reader :target, :mutable

      def initialize(target:, mutable:, line:, column:)
        super(line: line, column: column)
        @target = target          # Identifier or expression being borrowed
        @mutable = mutable        # true for &mut
      end
    end

    # Binary operation
    class BinaryOp < Expression
      attr_reader :left, :operator, :right

      def initialize(left:, operator:, right:, line:, column:)
        super(line: line, column: column)
        @left = left
        @operator = operator      # Token type (:PLUS, :MINUS, etc.)
        @right = right
      end
    end

    # Unary operation
    class UnaryOp < Expression
      attr_reader :operator, :operand

      def initialize(operator:, operand:, line:, column:)
        super(line: line, column: column)
        @operator = operator
        @operand = operand
      end
    end

    # Function call
    class FunctionCall < Expression
      attr_reader :callee, :arguments

      def initialize(callee:, arguments:, line:, column:)
        super(line: line, column: column)
        @callee = callee          # Identifier or member access
        @arguments = arguments    # Array of expressions
      end
    end

    # Member access: foo.bar or Disappointment::Fine
    class MemberAccess < Expression
      attr_reader :object, :member, :namespace

      def initialize(object:, member:, namespace: false, line:, column:)
        super(line: line, column: column)
        @object = object
        @member = member
        @namespace = namespace    # true for :: access
      end
    end

    # Range expression: 1..100
    class RangeExpr < Expression
      attr_reader :start_expr, :end_expr, :inclusive

      def initialize(start_expr:, end_expr:, inclusive: false, line:, column:)
        super(line: line, column: column)
        @start_expr = start_expr
        @end_expr = end_expr
        @inclusive = inclusive    # .. is exclusive, ..= is inclusive
      end
    end

    # Lambda/Closure: |x, y| { body }
    class Lambda < Expression
      attr_reader :params, :body, :captures

      def initialize(params:, body:, captures: [], line:, column:)
        super(line: line, column: column)
        @params = params          # Array of parameter names
        @body = body              # Block or single expression
        @captures = captures      # Variables captured from enclosing scope
      end
    end

    # ============================================
    # PATTERN MATCHING
    # ============================================

    class MatchExpr < Expression
      attr_reader :scrutinee, :arms

      def initialize(scrutinee:, arms:, line:, column:)
        super(line: line, column: column)
        @scrutinee = scrutinee    # Expression being matched
        @arms = arms              # Array of MatchArm
      end
    end

    class MatchArm < Node
      attr_reader :pattern, :guard, :body

      def initialize(pattern:, body:, guard: nil, line:, column:)
        super(line: line, column: column)
        @pattern = pattern        # Pattern node
        @guard = guard            # Optional guard expression (if condition)
        @body = body              # Expression to evaluate
      end
    end

    # Pattern nodes
    class Pattern < Node
    end

    class WildcardPattern < Pattern
      def initialize(line:, column:)
        super(line: line, column: column)
      end
    end

    class LiteralPattern < Pattern
      attr_reader :value

      def initialize(value:, line:, column:)
        super(line: line, column: column)
        @value = value            # Literal AST node
      end
    end

    class IdentifierPattern < Pattern
      attr_reader :name

      def initialize(name:, line:, column:)
        super(line: line, column: column)
        @name = name
      end
    end

    class TuplePattern < Pattern
      attr_reader :elements

      def initialize(elements:, line:, column:)
        super(line: line, column: column)
        @elements = elements      # Array of patterns
      end
    end

    # For matching Disappointment::Fine(x) or Maybe::Something(x)
    class ConstructorPattern < Pattern
      attr_reader :type_name, :variant, :inner_pattern

      def initialize(type_name:, variant:, inner_pattern:, line:, column:)
        super(line: line, column: column)
        @type_name = type_name    # "Disappointment", "Maybe"
        @variant = variant        # "Fine", "Awful", "Something", "Void"
        @inner_pattern = inner_pattern
      end
    end

    # ============================================
    # MONAD CONSTRUCTORS
    # ============================================

    # Disappointment::Fine(value) or Disappointment::Awful(error)
    class DisappointmentExpr < Expression
      attr_reader :variant, :value

      def initialize(variant:, value:, line:, column:)
        super(line: line, column: column)
        @variant = variant        # :fine or :awful
        @value = value
      end

      def fine?
        @variant == :fine
      end

      def awful?
        @variant == :awful
      end
    end

    # Maybe::Something(value) or Maybe::Void
    class MaybeExpr < Expression
      attr_reader :variant, :value

      def initialize(variant:, value: nil, line:, column:)
        super(line: line, column: column)
        @variant = variant        # :something or :void
        @value = value            # nil for Void
      end

      def something?
        @variant == :something
      end

      def void?
        @variant == :void
      end
    end

    # ============================================
    # TUPLE EXPRESSION
    # ============================================

    class TupleExpr < Expression
      attr_reader :elements

      def initialize(elements:, line:, column:)
        super(line: line, column: column)
        @elements = elements
      end
    end

    # ============================================
    # ASSIGNMENT
    # ============================================

    class Assignment < Expression
      attr_reader :target, :value

      def initialize(target:, value:, line:, column:)
        super(line: line, column: column)
        @target = target          # Must be regret variable
        @value = value
      end
    end
  end
end

