require 'test_helper'

# Story 1.3: values handed to the statistics (and on to Rserve) are plain
# numbers: Integers for whole values, as before, and Floats for fractions.
# R is replaced by a fake (the test container can't reach Rserve) that returns
# outlier cuts the way Rserve does: nil, a bare Float, or an Array of Floats.
class StatSampleValuesTest < ActiveSupport::TestCase
  class FakeR
    Result = Struct.new(:to_ruby)
    attr_reader :assigned
    def initialize(cuts = nil) = (@cuts = cuts; @assigned = [])
    def assign(_name, vect) = @assigned << vect
    def void_eval(_code) = nil
    def eval(name) = Result.new(name == "cuts" ? @cuts : @assigned.last)
  end

  class Probe
    include StatFunctions
    attr_reader :messages
    def initialize(conn) = (@conn = conn; @messages = {})
  end
  setup do
    @duser = FactoryBot.create(:duser)
    @metric = FactoryBot.create(:metric, duser_id: @duser.id, series_type: "metric")
    @event = FactoryBot.create(:metric, duser_id: @duser.id, series_type: "event")
    @review = Review.new(duser_id: @duser.id, metric_id: @metric.id, event_id: @event.id,
                         start_dt: 10.days.ago, end_dt: 1.day.from_now)
  end

  def add(metric, value, days_ago)
    DuserMetric.create!(duser_id: @duser.id, metric: metric, value: value, occur_dttm: days_ago.days.ago)
  end

  test "integer data reaches the statistics as Integers" do
    [120, 130, 125].each_with_index { |v, i| add(@metric, v, i + 1) }
    [2, 3].each_with_index { |v, i| add(@event, v, i + 1) }
    sample = StatSample.new(@review, FakeR.new)
    values = sample.ds.map { |row| row[1] }
    assert values.all?(Integer), values.inspect
    assert_equal [120, 130, 125].sort, sample.y_values.sort
  end

  test "decimal data reaches the statistics as Floats, not BigDecimal" do
    [182.4, 181.9, 183.0].each_with_index { |v, i| add(@metric, v, i + 1) }
    add(@event, 1.5, 1)
    sample = StatSample.new(@review, FakeR.new)
    values = sample.ds.map { |row| row[1] }
    assert values.none?(BigDecimal), values.map(&:class).inspect
    assert_includes values, 182.4
    assert_includes values, 183      # whole value stays an Integer
  end

  test "values sent to R are plain numbers" do
    add(@metric, 182.4, 1)
    add(@metric, 120, 2)
    r = FakeR.new
    StatSample.new(@review, r)
    assert r.assigned.flatten.none?(BigDecimal)
  end

  test "a single outlier returned as a bare Float becomes a one-item array" do
    assert_equal [90], Probe.new(FakeR.new(90.0)).remove_outliers([10, 11, 90], "metrics")
  end

  test "outliers returned as Floats match whole-number and decimal values" do
    cuts = Probe.new(FakeR.new([90.0, 1.5])).remove_outliers([10, 90, 1.5], "metrics")
    assert_equal [10], [10, 90, 1.5] - cuts
  end
end
