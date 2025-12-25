# frozen_string_literal: true

module Bad
  module Types
    # Base class for all Bad types
    class Type
      def ==(other)
        self.class == other.class
      end

      def to_s
        self.class.name.split('::').last.downcase
      end
    end

    # Primitive types
    class IntType < Type
      def to_s; 'int'; end
    end

    class FloatType < Type
      def to_s; 'float'; end
    end

    class BoolType < Type
      def to_s; 'bool'; end
    end

    class StrType < Type
      def to_s; 'str'; end
    end

    # Unit type (empty tuple, void return)
    class UnitType < Type
      def to_s; '()'; end
    end

    # Tuple type
    class TupleType < Type
      attr_reader :elements

      def initialize(elements)
        @elements = elements
      end

      def ==(other)
        other.is_a?(TupleType) && @elements == other.elements
      end

      def to_s
        "(#{@elements.map(&:to_s).join(', ')})"
      end
    end

    # Range type
    class RangeType < Type
      attr_reader :element_type

      def initialize(element_type = IntType.new)
        @element_type = element_type
      end

      def to_s
        "Range<#{@element_type}>"
      end
    end

    # Function type (for closures and function references)
    class FunctionType < Type
      attr_reader :param_types, :return_type

      def initialize(param_types, return_type)
        @param_types = param_types
        @return_type = return_type
      end

      def to_s
        "fn(#{@param_types.map(&:to_s).join(', ')}) -> #{@return_type}"
      end
    end

    # Reference type (for borrows)
    class RefType < Type
      attr_reader :inner_type, :mutable, :lifetime

      def initialize(inner_type, mutable: false, lifetime: nil)
        @inner_type = inner_type
        @mutable = mutable
        @lifetime = lifetime
      end

      def ==(other)
        other.is_a?(RefType) &&
          @inner_type == other.inner_type &&
          @mutable == other.mutable
      end

      def to_s
        mut = @mutable ? 'mut ' : ''
        lt = @lifetime ? "#{@lifetime} " : ''
        "&#{lt}#{mut}#{@inner_type}"
      end
    end

    # The Disappointment<T, E> monad - there are no exceptions in Bad
    # Only varying degrees of disappointment
    class DisappointmentType < Type
      attr_reader :ok_type, :err_type

      def initialize(ok_type, err_type)
        @ok_type = ok_type
        @err_type = err_type
      end

      def ==(other)
        other.is_a?(DisappointmentType) &&
          @ok_type == other.ok_type &&
          @err_type == other.err_type
      end

      def to_s
        "Disappointment<#{@ok_type}, #{@err_type}>"
      end
    end

    # The Maybe type - because null is too mainstream
    class MaybeType < Type
      attr_reader :inner_type

      def initialize(inner_type)
        @inner_type = inner_type
      end

      def ==(other)
        other.is_a?(MaybeType) && @inner_type == other.inner_type
      end

      def to_s
        "Maybe<#{@inner_type}>"
      end
    end

    # Type inference helper
    class TypeInferer
      def self.infer(value)
        case value
        when Integer then IntType.new
        when Float then FloatType.new
        when String then StrType.new
        when true, false then BoolType.new
        when nil then UnitType.new
        when Array then TupleType.new(value.map { |v| infer(v) })
        when Range then RangeType.new(infer(value.first))
        when Values::Disappointment
          DisappointmentType.new(infer(value.value), StrType.new)
        when Values::Maybe
          MaybeType.new(value.something? ? infer(value.value) : UnitType.new)
        else
          raise "Cannot infer type for: #{value.class}"
        end
      end
    end
  end

  # Runtime value wrappers
  module Values
    # Wrapper for all Bad values with ownership tracking
    class Value
      attr_reader :data, :type
      attr_accessor :owned_by, :moved, :borrow_count, :mutable_borrowed

      def initialize(data, type: nil)
        @data = data
        @type = type || Types::TypeInferer.infer(data)
        @owned_by = nil
        @moved = false
        @borrow_count = 0
        @mutable_borrowed = false
      end

      def moved?
        @moved
      end

      def borrowed?
        @borrow_count > 0
      end

      def mutably_borrowed?
        @mutable_borrowed
      end

      def to_s
        @data.to_s
      end

      def inspect
        "<Value #{@data.inspect} : #{@type} owned_by=#{@owned_by} moved=#{@moved}>"
      end
    end

    # Disappointment monad variants
    class Disappointment
      attr_reader :variant, :value

      def initialize(variant, value)
        @variant = variant  # :fine or :awful
        @value = value
      end

      def fine?
        @variant == :fine
      end

      def awful?
        @variant == :awful
      end

      def to_s
        if fine?
          "Disappointment::Fine(#{@value})"
        else
          "Disappointment::Awful(#{@value})"
        end
      end
    end

    # Maybe monad variants
    class Maybe
      attr_reader :variant, :value

      def initialize(variant, value = nil)
        @variant = variant  # :something or :void
        @value = value
      end

      def something?
        @variant == :something
      end

      def void?
        @variant == :void
      end

      def to_s
        if something?
          "Maybe::Something(#{@value})"
        else
          "Maybe::Void"
        end
      end
    end

    # Reference value (borrow)
    class Reference
      attr_reader :target_name, :mutable, :lifetime

      def initialize(target_name, mutable: false, lifetime: nil)
        @target_name = target_name
        @mutable = mutable
        @lifetime = lifetime
      end

      def to_s
        mut = @mutable ? 'mut ' : ''
        "&#{mut}#{@target_name}"
      end
    end

    # Closure value
    class Closure
      attr_reader :params, :body, :captured_scope, :ast_node

      def initialize(params:, body:, captured_scope:, ast_node:)
        @params = params
        @body = body
        @captured_scope = captured_scope
        @ast_node = ast_node
      end

      def to_s
        "|#{@params.join(', ')}| { ... }"
      end
    end
  end
end

