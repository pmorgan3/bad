# frozen_string_literal: true

module Bad
  # A REPL for the Bad programming language
  # Interactive mode for faster disappointment
  class REPL
    BANNER = <<~BANNER
      ╔═══════════════════════════════════════════════════════════╗
      ║                                                           ║
      ║   ██████╗  █████╗ ██████╗     ██╗      █████╗ ███╗   ██╗  ║
      ║   ██╔══██╗██╔══██╗██╔══██╗    ██║     ██╔══██╗████╗  ██║  ║
      ║   ██████╔╝███████║██║  ██║    ██║     ███████║██╔██╗ ██║  ║
      ║   ██╔══██╗██╔══██║██║  ██║    ██║     ██╔══██║██║╚██╗██║  ║
      ║   ██████╔╝██║  ██║██████╔╝    ███████╗██║  ██║██║ ╚████║  ║
      ║   ╚═════╝ ╚═╝  ╚═╝╚═════╝     ╚══════╝╚═╝  ╚═╝╚═╝  ╚═══╝  ║
      ║                                                           ║
      ║   "Where every line is a new opportunity for regret"      ║
      ║                                                           ║
      ║   Version: #{VERSION.ljust(46)}║
      ║                                                           ║
      ║   Commands:                                                ║
      ║     :quit, :q     Exit the REPL                           ║
      ║     :help, :h     Show this help                          ║
      ║     :stats, :s    Show borrow checker suffering stats     ║
      ║     :graph, :g    Show lifetime graph                     ║
      ║     :clear, :c    Clear the current session               ║
      ║                                                           ║
      ╚═══════════════════════════════════════════════════════════╝
    BANNER

    def initialize
      @interpreter = Interpreter.new
      @history = []
      @line_number = 1
    end

    def run
      puts BANNER
      puts

      loop do
        print prompt
        input = gets

        break if input.nil?  # Handle Ctrl+D

        input = input.chomp
        next if input.empty?

        break if handle_command(input)

        evaluate(input)
        @line_number += 1
      end

      puts "\nGoodbye! May your future languages have compile-time checks. 👋"
    end

    private

    def prompt
      "bad:#{@line_number}> "
    end

    def handle_command(input)
      case input.strip
      when ':quit', ':q'
        true
      when ':help', ':h'
        puts BANNER
        false
      when ':stats', ':s'
        puts @interpreter.borrow_checker.suffering_report
        false
      when ':graph', ':g'
        puts @interpreter.borrow_checker.lifetime_graph.to_s
        false
      when ':clear', ':c'
        @interpreter = Interpreter.new
        @line_number = 1
        puts "Session cleared. Fresh disappointment awaits!"
        false
      else
        nil  # Not a command
      end
    end

    def evaluate(input)
      @history << input

      begin
        start_time = Time.now
        result = @interpreter.run(input, '<repl>')
        elapsed = Time.now - start_time

        if result.nil?
          puts "=> ()"
        else
          puts "=> #{format_result(result)}"
        end

        # Show timing for extra suffering awareness
        puts "   (#{(elapsed * 1000).round(2)}ms)" if elapsed > 0.01

      rescue Bad::Error => e
        puts e.format
      rescue StandardError => e
        puts "Internal Error: #{e.message}"
        puts e.backtrace.first(5).join("\n") if ENV['BAD_DEBUG']
      end
    end

    def format_result(result)
      case result
      when Values::Disappointment
        result.to_s
      when Values::Maybe
        result.to_s
      when Values::Reference
        result.to_s
      when Values::Closure
        result.to_s
      when String
        result.inspect
      when Array
        "(#{result.map { |v| format_result(v) }.join(', ')})"
      when Range
        "#{result.first}..#{result.last}"
      else
        result.to_s
      end
    end
  end
end

