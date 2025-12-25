# frozen_string_literal: true

require_relative '../lib/bad'

RSpec.describe Bad::BorrowChecker do
  let(:checker) { Bad::BorrowChecker.new }
  let(:scope) { Bad::Scope.new(depth: 0) }

  describe 'ownership registration' do
    it 'registers owners in the lifetime graph' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: false)
      
      expect(scope.lookup('x')).to eq(42)
      expect(checker.lifetime_graph.nodes['x']).to be_owner
    end
  end

  describe 'move semantics' do
    it 'invalidates moved variables' do
      checker.register_owner(name: 'x', scope: scope, value: 'data', mutable: false)
      
      checker.move_value(name: 'x', scope: scope)
      
      expect {
        checker.validate_read(name: 'x', scope: scope)
      }.to raise_error(Bad::UseAfterMoveError)
    end
  end

  describe 'immutable borrowing' do
    it 'allows multiple immutable borrows' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: false)
      
      ref1 = checker.borrow(name: 'x', scope: scope)
      ref2 = checker.borrow(name: 'x', scope: scope)
      
      expect(ref1).to be_a(Bad::Values::Reference)
      expect(ref2).to be_a(Bad::Values::Reference)
    end

    it 'prevents moving while borrowed' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: false)
      checker.borrow(name: 'x', scope: scope)
      
      expect {
        checker.move_value(name: 'x', scope: scope)
      }.to raise_error(Bad::BorrowError)
    end
  end

  describe 'mutable borrowing' do
    it 'creates mutable references' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: true)
      
      ref = checker.borrow_mut(name: 'x', scope: scope)
      
      expect(ref).to be_a(Bad::Values::Reference)
      expect(ref.mutable).to be true
    end

    it 'prevents borrowing immutable variables mutably' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: false)
      
      expect {
        checker.borrow_mut(name: 'x', scope: scope)
      }.to raise_error(Bad::BorrowError)
    end

    it 'prevents immutable borrow while mutably borrowed' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: true)
      checker.borrow_mut(name: 'x', scope: scope)
      
      expect {
        checker.borrow(name: 'x', scope: scope)
      }.to raise_error(Bad::MutableBorrowWhileBorrowedError)
    end

    it 'prevents reading while mutably borrowed' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: true)
      checker.borrow_mut(name: 'x', scope: scope)
      
      expect {
        checker.validate_read(name: 'x', scope: scope)
      }.to raise_error(Bad::UseWhileMutablyBorrowedError)
    end
  end

  describe 'exhaustive match validation' do
    it 'requires all Disappointment variants to be matched' do
      arms = [
        OpenStruct.new(pattern: Bad::AST::ConstructorPattern.new(
          type_name: 'Disappointment',
          variant: 'Fine',
          inner_pattern: nil,
          line: 1,
          column: 1
        ))
      ]
      
      expect {
        checker.validate_exhaustive_match(
          scrutinee_type: Bad::Types::DisappointmentType.new(
            Bad::Types::IntType.new,
            Bad::Types::StrType.new
          ),
          arms: arms,
          line: 1,
          column: 1
        )
      }.to raise_error(Bad::NonExhaustivePatternError)
    end

    it 'accepts wildcard patterns' do
      arms = [
        OpenStruct.new(pattern: Bad::AST::WildcardPattern.new(line: 1, column: 1))
      ]
      
      expect {
        checker.validate_exhaustive_match(
          scrutinee_type: Bad::Types::DisappointmentType.new(
            Bad::Types::IntType.new,
            Bad::Types::StrType.new
          ),
          arms: arms,
          line: 1,
          column: 1
        )
      }.not_to raise_error
    end
  end

  describe 'suffering report' do
    it 'generates a report' do
      checker.register_owner(name: 'x', scope: scope, value: 42, mutable: false)
      checker.borrow(name: 'x', scope: scope)
      
      report = checker.suffering_report
      
      expect(report).to include('SUFFERING')
      expect(report).to include('Borrows')
    end
  end
end

