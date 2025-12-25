# frozen_string_literal: true

require_relative '../lib/bad'

RSpec.describe Bad::Parser do
  def parse(source)
    lexer = Bad::Lexer.new(source)
    tokens = lexer.tokenize
    parser = Bad::Parser.new(tokens, source_lines: source.lines)
    parser.parse
  end

  describe 'function declarations' do
    it 'parses fn_evitable functions' do
      ast = parse('fn_evitable add(x: int, y: int) -> int { x + y }')
      
      func = ast.declarations.first
      expect(func).to be_a(Bad::AST::FunctionDecl)
      expect(func.name).to eq('add')
      expect(func).to be_evitable
      expect(func.params.length).to eq(2)
      expect(func.params[0].name).to eq('x')
      expect(func.return_type.name).to eq('int')
    end

    it 'parses fn_messy functions' do
      ast = parse('fn_messy main() { io::print("hello") }')
      
      func = ast.declarations.first
      expect(func).to be_a(Bad::AST::FunctionDecl)
      expect(func.name).to eq('main')
      expect(func).to be_messy
    end

    it 'parses borrowed parameters' do
      ast = parse('fn_evitable borrow(&x: int) -> int { x }')
      
      func = ast.declarations.first
      param = func.params.first
      expect(param.ownership).to eq(:borrowed)
    end

    it 'parses mutably borrowed parameters' do
      ast = parse('fn_evitable mutate(&mut x: int) -> int { x }')
      
      func = ast.declarations.first
      param = func.params.first
      expect(param.ownership).to eq(:borrowed_mut)
    end
  end

  describe 'variable declarations' do
    it 'parses let bindings' do
      ast = parse('let x = 42')
      
      decl = ast.declarations.first
      expect(decl).to be_a(Bad::AST::VariableDecl)
      expect(decl.name).to eq('x')
      expect(decl.mutable).to be false
    end

    it 'parses regret bindings' do
      ast = parse('regret y = "mutable"')
      
      decl = ast.declarations.first
      expect(decl).to be_a(Bad::AST::VariableDecl)
      expect(decl.name).to eq('y')
      expect(decl.mutable).to be true
    end
  end

  describe 'expressions' do
    it 'parses binary operations' do
      ast = parse('let x = 1 + 2 * 3')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::BinaryOp)
      expect(expr.operator).to eq(:PLUS)
    end

    it 'parses range expressions' do
      ast = parse('let r = 1..10')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::RangeExpr)
      expect(expr.start_expr.value).to eq(1)
      expect(expr.end_expr.value).to eq(10)
    end

    it 'parses lambda expressions' do
      ast = parse('let f = |x, y| x + y')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::Lambda)
      expect(expr.params).to eq(%w[x y])
    end

    it 'parses Disappointment constructors' do
      ast = parse('let ok = Disappointment::Fine(42)')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::DisappointmentExpr)
      expect(expr.variant).to eq(:fine)
    end

    it 'parses Maybe constructors' do
      ast = parse('let some = Maybe::Something(1)')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::MaybeExpr)
      expect(expr.variant).to eq(:something)
    end

    it 'parses borrow expressions' do
      ast = parse('let r = &x')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::BorrowExpr)
      expect(expr.mutable).to be false
    end

    it 'parses mutable borrow expressions' do
      ast = parse('let r = &mut x')
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::BorrowExpr)
      expect(expr.mutable).to be true
    end
  end

  describe 'match expressions' do
    it 'parses match with multiple arms' do
      source = <<~BAD
        let result = match x {
          0 => "zero",
          1 => "one",
          _ => "other",
        }
      BAD
      ast = parse(source)
      
      expr = ast.declarations.first.value
      expect(expr).to be_a(Bad::AST::MatchExpr)
      expect(expr.arms.length).to eq(3)
    end

    it 'parses constructor patterns' do
      source = <<~BAD
        match result {
          Disappointment::Fine(x) => x,
          Disappointment::Awful(e) => 0,
        }
      BAD
      ast = parse(source)
      
      match_expr = ast.declarations.first.expression
      expect(match_expr.arms.first.pattern).to be_a(Bad::AST::ConstructorPattern)
    end

    it 'parses tuple patterns' do
      source = <<~BAD
        match pair {
          (0, 0) => "origin",
          (x, y) => "point",
        }
      BAD
      ast = parse(source)
      
      match_expr = ast.declarations.first.expression
      expect(match_expr.arms.first.pattern).to be_a(Bad::AST::TuplePattern)
    end
  end
end

