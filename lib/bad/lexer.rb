# frozen_string_literal: true

module Bad
  # Lexer for the Bad programming language
  # Transforms source code into tokens with maximum inefficiency
  class Lexer
    attr_reader :source, :tokens, :current_line, :current_column

    def initialize(source)
      @source = source
      @tokens = []
      @pos = 0
      @current_line = 1
      @current_column = 1
      @source_lines = source.lines
    end

    def tokenize
      while @pos < @source.length
        tokenize_next
      end

      @tokens << Token.new(:EOF, nil, line: @current_line, column: @current_column)
      @tokens
    end

    private

    def current_char
      @source[@pos]
    end

    def peek(offset = 1)
      @source[@pos + offset]
    end

    def advance
      char = current_char
      @pos += 1
      
      if char == "\n"
        @current_line += 1
        @current_column = 1
      else
        @current_column += 1
      end
      
      char
    end

    def source_line(line_num)
      @source_lines[line_num - 1]&.chomp || ''
    end

    def add_token(type, value, start_line: @current_line, start_column: @current_column)
      @tokens << Token.new(type, value, line: start_line, column: start_column)
    end

    def tokenize_next
      skip_whitespace
      skip_comments
      
      return if @pos >= @source.length

      start_line = @current_line
      start_column = @current_column
      char = current_char

      case char
      when "\n"
        advance
        # We could track newlines for significant whitespace, but we don't
        # Because Bad doesn't care about your formatting preferences
        
      when '"'
        tokenize_string(start_line, start_column)
        
      when "'"
        # Could be a lifetime annotation or a char literal
        # Bad doesn't have char literals. Only disappointment.
        tokenize_lifetime(start_line, start_column)

      when '0'..'9'
        tokenize_number(start_line, start_column)

      when 'a'..'z', 'A'..'Z', '_'
        tokenize_identifier_or_keyword(start_line, start_column)

      when '+'
        advance
        add_token(:PLUS, '+', start_line: start_line, start_column: start_column)

      when '-'
        advance
        if current_char == '>'
          advance
          add_token(:ARROW, '->', start_line: start_line, start_column: start_column)
        else
          add_token(:MINUS, '-', start_line: start_line, start_column: start_column)
        end

      when '*'
        advance
        add_token(:STAR, '*', start_line: start_line, start_column: start_column)

      when '/'
        advance
        add_token(:SLASH, '/', start_line: start_line, start_column: start_column)

      when '%'
        advance
        add_token(:PERCENT, '%', start_line: start_line, start_column: start_column)

      when '='
        advance
        if current_char == '='
          advance
          add_token(:EQEQ, '==', start_line: start_line, start_column: start_column)
        elsif current_char == '>'
          advance
          add_token(:FAT_ARROW, '=>', start_line: start_line, start_column: start_column)
        else
          add_token(:EQ, '=', start_line: start_line, start_column: start_column)
        end

      when '!'
        advance
        if current_char == '='
          advance
          add_token(:NEQ, '!=', start_line: start_line, start_column: start_column)
        else
          add_token(:NOT, '!', start_line: start_line, start_column: start_column)
        end

      when '<'
        advance
        if current_char == '='
          advance
          add_token(:LTE, '<=', start_line: start_line, start_column: start_column)
        else
          add_token(:LT, '<', start_line: start_line, start_column: start_column)
        end

      when '>'
        advance
        if current_char == '='
          advance
          add_token(:GTE, '>=', start_line: start_line, start_column: start_column)
        else
          add_token(:GT, '>', start_line: start_line, start_column: start_column)
        end

      when '&'
        advance
        if current_char == '&'
          advance
          add_token(:AND, '&&', start_line: start_line, start_column: start_column)
        else
          add_token(:AMPERSAND, '&', start_line: start_line, start_column: start_column)
        end

      when '|'
        advance
        if current_char == '|'
          advance
          add_token(:OR, '||', start_line: start_line, start_column: start_column)
        else
          add_token(:PIPE, '|', start_line: start_line, start_column: start_column)
        end

      when '('
        advance
        add_token(:LPAREN, '(', start_line: start_line, start_column: start_column)

      when ')'
        advance
        add_token(:RPAREN, ')', start_line: start_line, start_column: start_column)

      when '{'
        advance
        add_token(:LBRACE, '{', start_line: start_line, start_column: start_column)

      when '}'
        advance
        add_token(:RBRACE, '}', start_line: start_line, start_column: start_column)

      when '['
        advance
        add_token(:LBRACKET, '[', start_line: start_line, start_column: start_column)

      when ']'
        advance
        add_token(:RBRACKET, ']', start_line: start_line, start_column: start_column)

      when ','
        advance
        add_token(:COMMA, ',', start_line: start_line, start_column: start_column)

      when ':'
        advance
        if current_char == ':'
          advance
          add_token(:DOUBLE_COLON, '::', start_line: start_line, start_column: start_column)
        else
          add_token(:COLON, ':', start_line: start_line, start_column: start_column)
        end

      when ';'
        advance
        add_token(:SEMICOLON, ';', start_line: start_line, start_column: start_column)

      when '.'
        advance
        if current_char == '.'
          advance
          add_token(:DOTDOT, '..', start_line: start_line, start_column: start_column)
        else
          add_token(:DOT, '.', start_line: start_line, start_column: start_column)
        end

      else
        raise InvalidCharacterError.new(
          "Unexpected character: '#{char}'",
          line: start_line,
          column: start_column,
          source_line: source_line(start_line)
        )
      end
    end

    def skip_whitespace
      while @pos < @source.length && current_char =~ /[ \t\r]/
        advance
      end
    end

    def skip_comments
      return unless current_char == '/'

      if peek == '/'
        # Single-line comment
        advance while @pos < @source.length && current_char != "\n"
      elsif peek == '*'
        # Multi-line comment (nested comments supported, because we hate you)
        start_line = @current_line
        start_column = @current_column
        advance # /
        advance # *
        nesting = 1

        while @pos < @source.length && nesting > 0
          if current_char == '/' && peek == '*'
            advance
            advance
            nesting += 1
          elsif current_char == '*' && peek == '/'
            advance
            advance
            nesting -= 1
          else
            advance
          end
        end

        if nesting > 0
          raise LexerError.new(
            "Unterminated multi-line comment",
            line: start_line,
            column: start_column,
            source_line: source_line(start_line)
          )
        end
        
        skip_whitespace
        skip_comments
      end
    end

    def tokenize_string(start_line, start_column)
      advance # Opening quote
      value = ''

      while @pos < @source.length && current_char != '"'
        if current_char == '\\'
          advance
          value += case current_char
                   when 'n' then "\n"
                   when 't' then "\t"
                   when 'r' then "\r"
                   when '\\' then "\\"
                   when '"' then '"'
                   else
                     raise LexerError.new(
                       "Invalid escape sequence: \\#{current_char}",
                       line: @current_line,
                       column: @current_column,
                       source_line: source_line(@current_line)
                     )
                   end
          advance
        elsif current_char == "\n"
          raise UnterminatedStringError.new(
            "Unterminated string literal (newline in string)",
            line: start_line,
            column: start_column,
            source_line: source_line(start_line)
          )
        else
          value += advance
        end
      end

      if @pos >= @source.length
        raise UnterminatedStringError.new(
          "Unterminated string literal",
          line: start_line,
          column: start_column,
          source_line: source_line(start_line)
        )
      end

      advance # Closing quote
      add_token(:STRING, value, start_line: start_line, start_column: start_column)
    end

    def tokenize_lifetime(start_line, start_column)
      advance # '
      
      unless current_char =~ /[a-z]/
        raise LexerError.new(
          "Expected lifetime identifier after apostrophe (e.g., 'a, 'static)",
          line: start_line,
          column: start_column,
          source_line: source_line(start_line)
        )
      end

      name = ''
      while @pos < @source.length && current_char =~ /[a-z0-9_]/
        name += advance
      end

      add_token(:LIFETIME, "'#{name}", start_line: start_line, start_column: start_column)
    end

    def tokenize_number(start_line, start_column)
      value = ''
      is_float = false

      while @pos < @source.length && current_char =~ /[0-9]/
        value += advance
      end

      # Check for decimal point
      if current_char == '.' && peek =~ /[0-9]/
        is_float = true
        value += advance # .
        
        while @pos < @source.length && current_char =~ /[0-9]/
          value += advance
        end
      end

      if is_float
        add_token(:FLOAT, value.to_f, start_line: start_line, start_column: start_column)
      else
        add_token(:INTEGER, value.to_i, start_line: start_line, start_column: start_column)
      end
    end

    def tokenize_identifier_or_keyword(start_line, start_column)
      value = ''

      while @pos < @source.length && current_char =~ /[a-zA-Z0-9_]/
        value += advance
      end

      # Check if it's the special underscore wildcard
      if value == '_'
        add_token(:UNDERSCORE, '_', start_line: start_line, start_column: start_column)
        return
      end

      # Check if it's a keyword
      if Token::KEYWORDS.key?(value)
        add_token(Token::KEYWORDS[value], value, start_line: start_line, start_column: start_column)
      else
        add_token(:IDENTIFIER, value, start_line: start_line, start_column: start_column)
      end
    end
  end
end

