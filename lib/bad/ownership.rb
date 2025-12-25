# frozen_string_literal: true

module Bad
  # Ownership tracking for the Runtime Borrow Checker
  # Because someone has to keep track of this mess
  module Ownership
    # Tracks the ownership state of a variable
    class OwnershipState
      attr_reader :name, :value
      attr_accessor :moved, :move_location, :immutable_borrows, :mutable_borrow

      def initialize(name:, value:, mutable: false)
        @name = name
        @value = value
        @mutable = mutable
        @moved = false
        @move_location = nil
        @immutable_borrows = []    # Array of borrower names/locations
        @mutable_borrow = nil      # Single mutable borrower
      end

      def mutable?
        @mutable
      end

      def moved?
        @moved
      end

      def borrowed?
        !@immutable_borrows.empty?
      end

      def mutably_borrowed?
        !@mutable_borrow.nil?
      end

      def can_move?
        !borrowed? && !mutably_borrowed?
      end

      def can_borrow_immutably?
        !moved? && !mutably_borrowed?
      end

      def can_borrow_mutably?
        !moved? && !borrowed? && !mutably_borrowed?
      end

      def can_read?
        !moved? && !mutably_borrowed?
      end

      def can_write?
        mutable? && !moved? && !borrowed? && !mutably_borrowed?
      end

      def move!(location: nil)
        @moved = true
        @move_location = location
      end

      def add_immutable_borrow(borrower)
        @immutable_borrows << borrower
      end

      def remove_immutable_borrow(borrower)
        @immutable_borrows.delete(borrower)
      end

      def set_mutable_borrow(borrower)
        @mutable_borrow = borrower
      end

      def clear_mutable_borrow
        @mutable_borrow = nil
      end

      def to_s
        status = []
        status << 'moved' if moved?
        status << "borrowed(#{@immutable_borrows.length})" if borrowed?
        status << "mut_borrowed(#{@mutable_borrow})" if mutably_borrowed?
        status << 'valid' if status.empty?
        
        "#{@name}: #{status.join(', ')}"
      end
    end

    # Tracks all active borrows
    class BorrowTracker
      def initialize
        @active_borrows = {}  # borrow_id => { target: name, mutable: bool, scope_depth: int }
        @next_borrow_id = 0
      end

      def create_borrow(target:, mutable:, scope_depth:)
        borrow_id = @next_borrow_id
        @next_borrow_id += 1

        @active_borrows[borrow_id] = {
          target: target,
          mutable: mutable,
          scope_depth: scope_depth,
          created_at: Time.now  # For debugging/profiling the slowness
        }

        borrow_id
      end

      def release_borrow(borrow_id)
        @active_borrows.delete(borrow_id)
      end

      def release_borrows_at_depth(depth)
        @active_borrows.delete_if { |_, info| info[:scope_depth] >= depth }
      end

      def borrows_for(target)
        @active_borrows.select { |_, info| info[:target] == target }
      end

      def has_mutable_borrow?(target)
        borrows_for(target).any? { |_, info| info[:mutable] }
      end

      def has_any_borrow?(target)
        borrows_for(target).any?
      end

      def immutable_borrow_count(target)
        borrows_for(target).count { |_, info| !info[:mutable] }
      end

      def active_borrows
        @active_borrows.dup
      end

      def to_s
        return "No active borrows" if @active_borrows.empty?
        
        @active_borrows.map do |id, info|
          mut = info[:mutable] ? '&mut' : '&'
          "  [#{id}] #{mut} #{info[:target]} (depth: #{info[:scope_depth]})"
        end.join("\n")
      end
    end
  end
end

