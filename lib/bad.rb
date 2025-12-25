# frozen_string_literal: true

# The Bad Programming Language Interpreter
# "Every line of code is a new opportunity for runtime disappointment"

module Bad
  VERSION = '0.1.0'

  # Custom error hierarchy
  class Error < StandardError
    attr_reader :line, :column, :source_line

    def initialize(message, line: nil, column: nil, source_line: nil)
      @line = line
      @column = column
      @source_line = source_line
      super(message)
    end

    def format
      output = ["Bad::#{self.class.name.split('::').last}: #{message}"]
      
      if line && source_line
        output << "  --> line #{line}, column #{column || 0}"
        output << "    |"
        output << "  #{line.to_s.rjust(3)} | #{source_line}"
        if column
          output << "    | #{' ' * column}^ here"
        end
        output << "    |"
      end
      
      output << "  (The compiler would have caught this. If we had one.)"
      output.join("\n")
    end
  end

  # Lexer errors
  class LexerError < Error; end
  class UnterminatedStringError < LexerError; end
  class InvalidCharacterError < LexerError; end

  # Parser errors
  class ParserError < Error; end
  class UnexpectedTokenError < ParserError; end
  class NonExhaustiveMatchError < ParserError; end

  # Runtime errors (the fun ones)
  class RuntimeError < Error; end
  class UseAfterMoveError < RuntimeError; end
  class BorrowError < RuntimeError; end
  class MutableBorrowWhileBorrowedError < BorrowError; end
  class UseWhileMutablyBorrowedError < BorrowError; end
  class LifetimeError < RuntimeError; end
  class ReferenceOutlivesOwnerError < LifetimeError; end
  class TypeMismatchError < RuntimeError; end
  class ImmutableAssignmentError < RuntimeError; end
  class LoopDetectedError < RuntimeError; end
  class NonExhaustivePatternError < RuntimeError; end
end

require_relative 'bad/token'
require_relative 'bad/lexer'
require_relative 'bad/ast'
require_relative 'bad/parser'
require_relative 'bad/types'
require_relative 'bad/ownership'
require_relative 'bad/lifetime_graph'
require_relative 'bad/scope'
require_relative 'bad/borrow_checker'
require_relative 'bad/interpreter'
require_relative 'bad/repl'

