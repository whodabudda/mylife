require 'test_helper'

# Story 1.3: decimal values.
class DuserMetricTest < ActiveSupport::TestCase
  setup do
    @duser = FactoryBot.create(:duser)
    @metric = FactoryBot.create(:metric, duser_id: @duser.id)
  end

  def entry(value)
    DuserMetric.new(duser_id: @duser.id, metric: @metric, value: value, occur_dttm: Time.current)
  end

  test "a decimal value reads back unchanged, as a Float" do
    dm = entry(182.4)
    dm.save!
    assert_equal 182.4, dm.reload.value
    assert_kind_of Float, dm.value
  end

  test "whole numbers read back as Integers, as before the change" do
    dm = entry(7)
    dm.save!
    assert_equal 7, dm.reload.value
    assert_kind_of Integer, dm.value
  end

  test "keeps three decimal places" do
    dm = entry("41.725")
    dm.save!
    assert_equal 41.725, dm.reload.value
  end

  test "zero is allowed; negative and non-numeric values are not" do
    assert entry(0).valid?
    assert_not entry(-0.3).valid?
    assert_not entry("abc").valid?
    assert_not entry(nil).valid?
  end

  test "JSON carries numbers, not strings" do
    dm = entry(182.4)
    dm.save!
    assert_equal 182.4, JSON.parse(dm.reload.to_json)["value"]
    dm.update!(value: 7)
    assert_equal 7, JSON.parse(dm.reload.to_json)["value"]
  end

  test "normalize_value handles BigDecimal, strings and nil" do
    assert_equal 7, DuserMetric.normalize_value(BigDecimal("7.000"))
    assert_equal 6.4, DuserMetric.normalize_value(BigDecimal("6.400"))
    assert_equal 6.4, DuserMetric.normalize_value("6.4")
    assert_nil DuserMetric.normalize_value(nil)
  end
end
