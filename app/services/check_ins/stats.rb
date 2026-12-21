module CheckIns
  # Completion numbers per manager and month, in one query however many people
  # there are. Cancelled check-ins aren't counted. Disputed ones are held but
  # don't count as done.
  class Stats
    Cell = Struct.new(:total, :done, :confirmed, :missed, :disputed, keyword_init: true) do
      def self.zero = new(total: 0, done: 0, confirmed: 0, missed: 0, disputed: 0)
      def +(other) = self.class.new(**to_h.merge(other.to_h) { |_, a, b| a + b })
      def rate     = total.zero? ? nil : (done * 100.0 / total).round
      def to_s     = total.zero? ? "–" : "#{done}/#{total}"

      # :missed, :done, :open or :none
      def state
        return :none if total.zero?
        return :missed if missed.positive?
        done == total ? :done : :open
      end
    end

    attr_reader :months

    def initialize(company, months:)
      @months = months.map(&:beginning_of_month)
      @cells  = Hash.new { |h, k| h[k] = Hash.new { Cell.zero } }
      company.check_ins.where(month: @months).where.not(status: "cancelled")
             .group(:manager_membership_id, :month, :status, Arel.sql("disputed_at IS NOT NULL")).count
             .each { |(manager, month, status, disputed), n| add(manager, month, status, disputed, n) }
    end

    def manager_ids = @cells.keys
    def cell(manager_id, month) = @cells.key?(manager_id) ? @cells[manager_id][month] : Cell.zero
    def month(month) = manager_ids.sum(Cell.zero) { |id| cell(id, month) }

    private

    def add(manager, month, status, disputed, count)
      held     = status.in?(%w[logged confirmed])
      disputed = status == "logged" && disputed
      @cells[manager][month] += Cell.new(total: count,
                                         done: held && !disputed ? count : 0,
                                         confirmed: status == "confirmed" ? count : 0,
                                         missed: status == "missed" ? count : 0,
                                         disputed: disputed ? count : 0)
    end
  end
end
