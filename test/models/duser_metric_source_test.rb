require "test_helper"

# Story 1.4: entry source and external_id.
class DuserMetricSourceTest < ActiveSupport::TestCase
  setup do
    @duser = FactoryBot.create(:duser)
    @metric = FactoryBot.create(:metric, duser_id: @duser.id)
  end

  def manual(value)
    DuserMetric.create!(duser_id: @duser.id, metric: @metric, value: value, occur_dttm: Time.current)
  end

  test "new entries default to manual with no external_id" do
    entry = manual(5)
    assert_equal "manual", entry.reload.source
    assert_nil entry.external_id
  end

  test "source must be a known one" do
    entry = DuserMetric.new(duser_id: @duser.id, metric: @metric, value: 5, occur_dttm: Time.current, source: "carrier_pigeon")
    assert_not entry.valid?
    assert_includes entry.errors[:source], "is not included in the list"
  end

  test "manual entries without external_id never collide" do
    manual(5)
    assert_nothing_raised { manual(5) }
    assert_equal 2, DuserMetric.where(duser_id: @duser.id, metric_id: @metric.id, source: "manual").count
  end

  test "upsert twice with the same key keeps one row with the latest value" do
    day = Time.zone.parse("2026-03-01 12:00")
    first = DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom",
                                            external_id: "2026-03-01", value: 71.5, occur_dttm: day)
    second = DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom",
                                             external_id: "2026-03-01", value: 74.2, occur_dttm: day)
    assert_equal first.id, second.id
    assert_equal 1, DuserMetric.where(source: "dexcom", external_id: "2026-03-01").count
    assert_equal 74.2, second.reload.value
  end

  test "different days or sources are separate rows" do
    t = Time.current
    DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom", external_id: "2026-03-01", value: 1, occur_dttm: t)
    DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom", external_id: "2026-03-02", value: 2, occur_dttm: t)
    DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "kardia", external_id: "2026-03-01", value: 3, occur_dttm: t)
    assert_equal 3, DuserMetric.where(duser_id: @duser.id).count
  end

  test "the database rejects a duplicate source key" do
    t = Time.current
    DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom", external_id: "2026-03-01", value: 1, occur_dttm: t)
    dup = DuserMetric.new(duser_id: @duser.id, metric: @metric, value: 2, occur_dttm: t, source: "dexcom", external_id: "2026-03-01")
    assert_raises(ActiveRecord::RecordNotUnique) { dup.save! }
  end

  test "upsert requires an external_id" do
    assert_raises(ArgumentError) do
      DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom", external_id: nil, value: 1, occur_dttm: Time.current)
    end
  end

  test "a clone is a manual entry without external_id" do
    imported = DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom",
                                               external_id: "2026-03-01", value: 7, occur_dttm: Time.current)
    copy = imported.dup_as_manual
    copy.save!
    assert_equal ["manual", nil, 7], [copy.source, copy.external_id, copy.value]
  end
end
