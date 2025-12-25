# frozen_string_literal: true

module Bad
  # Token types for the Bad language
  # Every keyword was chosen to maximize developer regret
  class Token
    # Token type constants
    TYPES = {
      # Literals
      INTEGER: :INTEGER,
      FLOAT: :FLOAT,
      STRING: :STRING,
      BOOL_TRUE: :BOOL_TRUE,
      BOOL_FALSE: :BOOL_FALSE,

      # Identifiers & Keywords
      IDENTIFIER: :IDENTIFIER,
      
      # Function definitions (the fun ones)
      FN_EVITABLE: :FN_EVITABLE,     # Pure functions
      FN_MESSY: :FN_MESSY,           # Impure/IO functions
      
      # Variable binding
      LET: :LET,                     # Immutable binding
      REGRET: :REGRET,               # Mutable binding (you'll regret it)
      
      # Return
      YIELD_DEFEAT: :YIELD_DEFEAT,   # Explicit return
      
      # Type keywords
      INT_TYPE: :INT_TYPE,
      FLOAT_TYPE: :FLOAT_TYPE,
      BOOL_TYPE: :BOOL_TYPE,
      STR_TYPE: :STR_TYPE,
      
      # Monadic types
      DISAPPOINTMENT: :DISAPPOINTMENT,
      FINE: :FINE,                   # Disappointment::Fine
      AWFUL: :AWFUL,                 # Disappointment::Awful
      MAYBE: :MAYBE,
      SOMETHING: :SOMETHING,         # Maybe::Something
      VOID: :VOID,                   # Maybe::Void
      
      # Pattern matching
      MATCH: :MATCH,
      
      # Borrowing & Lifetimes
      AMPERSAND: :AMPERSAND,         # &
      MUT: :MUT,                     # mut (for &mut)
      LIFETIME: :LIFETIME,           # 'a, 'b, etc.
      
      # Operators
      PLUS: :PLUS,
      MINUS: :MINUS,
      STAR: :STAR,
      SLASH: :SLASH,
      PERCENT: :PERCENT,
      EQ: :EQ,                       # =
      EQEQ: :EQEQ,                   # ==
      NEQ: :NEQ,                     # !=
      LT: :LT,
      GT: :GT,
      LTE: :LTE,
      GTE: :GTE,
      AND: :AND,                     # &&
      OR: :OR,                       # ||
      NOT: :NOT,                     # !
      
      # Delimiters
      LPAREN: :LPAREN,
      RPAREN: :RPAREN,
      LBRACE: :LBRACE,
      RBRACE: :RBRACE,
      LBRACKET: :LBRACKET,
      RBRACKET: :RBRACKET,
      COMMA: :COMMA,
      COLON: :COLON,
      DOUBLE_COLON: :DOUBLE_COLON,   # ::
      SEMICOLON: :SEMICOLON,
      ARROW: :ARROW,                 # ->
      FAT_ARROW: :FAT_ARROW,         # =>
      PIPE: :PIPE,                   # |
      DOT: :DOT,
      DOTDOT: :DOTDOT,               # .. (range)
      UNDERSCORE: :UNDERSCORE,       # _ (wildcard pattern)

      # Special
      NEWLINE: :NEWLINE,
      EOF: :EOF,
    }.freeze

    # Keywords mapping
    KEYWORDS = {
      'fn_evitable' => :FN_EVITABLE,
      'fn_messy' => :FN_MESSY,
      'let' => :LET,
      'regret' => :REGRET,
      'yield_defeat' => :YIELD_DEFEAT,
      'int' => :INT_TYPE,
      'float' => :FLOAT_TYPE,
      'bool' => :BOOL_TYPE,
      'str' => :STR_TYPE,
      'Disappointment' => :DISAPPOINTMENT,
      'Fine' => :FINE,
      'Awful' => :AWFUL,
      'Maybe' => :MAYBE,
      'Something' => :SOMETHING,
      'Void' => :VOID,
      'match' => :MATCH,
      'mut' => :MUT,
      'true' => :BOOL_TRUE,
      'false' => :BOOL_FALSE,
    }.freeze

    attr_reader :type, :value, :line, :column, :length

    def initialize(type, value, line:, column:, length: nil)
      @type = type
      @value = value
      @line = line
      @column = column
      @length = length || value.to_s.length
    end

    def to_s
      "Token(#{type}, #{value.inspect}, #{line}:#{column})"
    end

    def inspect
      to_s
    end

    # Convenience predicate methods
    TYPES.each_key do |type|
      define_method("#{type.to_s.downcase}?") do
        @type == type
      end
    end

    def keyword?
      KEYWORDS.values.include?(@type)
    end

    def literal?
      %i[INTEGER FLOAT STRING BOOL_TRUE BOOL_FALSE].include?(@type)
    end

    def operator?
      %i[PLUS MINUS STAR SLASH PERCENT EQEQ NEQ LT GT LTE GTE AND OR NOT].include?(@type)
    end
  end
end

