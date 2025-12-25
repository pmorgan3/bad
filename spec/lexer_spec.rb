# frozen_string_literal: true

require_relative '../lib/bad'

RSpec.describe Bad::Lexer do
  describe '#tokenize' do
    it 'tokenizes basic keywords' do
      source = 'fn_evitable fn_messy let regret yield_defeat'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :FN_EVITABLE, :FN_MESSY, :LET, :REGRET, :YIELD_DEFEAT, :EOF
      ])
    end

    it 'tokenizes type keywords' do
      source = 'int float bool str'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :INT_TYPE, :FLOAT_TYPE, :BOOL_TYPE, :STR_TYPE, :EOF
      ])
    end

    it 'tokenizes monad keywords' do
      source = 'Disappointment Fine Awful Maybe Something Void'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :DISAPPOINTMENT, :FINE, :AWFUL, :MAYBE, :SOMETHING, :VOID, :EOF
      ])
    end

    it 'tokenizes lifetime annotations' do
      source = "'a 'b 'static"
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([:LIFETIME, :LIFETIME, :LIFETIME, :EOF])
      expect(tokens.map(&:value)).to eq(["'a", "'b", "'static", nil])
    end

    it 'tokenizes borrowing operators' do
      source = '&x &mut y'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :AMPERSAND, :IDENTIFIER, :AMPERSAND, :MUT, :IDENTIFIER, :EOF
      ])
    end

    it 'tokenizes literals' do
      source = '42 3.14 "hello" true false'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :INTEGER, :FLOAT, :STRING, :BOOL_TRUE, :BOOL_FALSE, :EOF
      ])
      expect(tokens[0].value).to eq(42)
      expect(tokens[1].value).to eq(3.14)
      expect(tokens[2].value).to eq('hello')
    end

    it 'tokenizes operators' do
      source = '+ - * / % == != < > <= >= && || !'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :PLUS, :MINUS, :STAR, :SLASH, :PERCENT,
        :EQEQ, :NEQ, :LT, :GT, :LTE, :GTE,
        :AND, :OR, :NOT, :EOF
      ])
    end

    it 'tokenizes delimiters' do
      source = '( ) { } [ ] , : :: ; -> => | . ..'
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens.map(&:type)).to eq([
        :LPAREN, :RPAREN, :LBRACE, :RBRACE, :LBRACKET, :RBRACKET,
        :COMMA, :COLON, :DOUBLE_COLON, :SEMICOLON,
        :ARROW, :FAT_ARROW, :PIPE, :DOT, :DOTDOT, :EOF
      ])
    end

    it 'handles comments' do
      source = <<~BAD
        let x = 1; // this is a comment
        let y = 2;
      BAD
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      identifiers = tokens.select { |t| t.type == :IDENTIFIER }
      expect(identifiers.map(&:value)).to eq(%w[x y])
    end

    it 'tracks line and column numbers' do
      source = "let x = 1;\nlet y = 2;"
      lexer = Bad::Lexer.new(source)
      tokens = lexer.tokenize

      expect(tokens[0].line).to eq(1)
      expect(tokens[0].column).to eq(1)

      # Second 'let' should be on line 2
      second_let = tokens.find { |t| t.value == 'y' }
      expect(second_let.line).to eq(2)
    end
  end
end

