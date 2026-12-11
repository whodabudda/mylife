require "test_helper"

# The edit modal sends duser_metric[field] to PATCH /duser_metrics/:id
# (the table row editor sends duser_metrics[<id>][field]; see
# duser_metrics_controller_test.rb).
class DuserMetricsModalUpdateTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @duser = FactoryBot.create(:duser)
    @other = FactoryBot.create(:duser)
    @metric = FactoryBot.create(:metric, duser_id: @duser.id, series_type: "metric")
    @metric2 = FactoryBot.create(:metric, duser_id: @duser.id, series_type: "metric")
    @entry = DuserMetric.create!(duser_id: @duser.id, metric: @metric, value: 1503, occur_dttm: 1.day.ago)
    sign_in @duser
  end

  def modal_patch(entry, attrs)
    patch duser_metric_path(entry), params: { duser_metric: attrs }, xhr: true
  end

  test "saves a decimal value, closes the modal and redraws the row" do
    modal_patch(@entry, value: "1483.6", metric_id: @metric.id)
    assert_response :success
    assert_equal 1483.6, @entry.reload.value
    assert_match(/Modal.getOrCreateInstance/, response.body)
    assert_match(/replaceWith/, response.body)
    assert_match(/tr_clone_#{@entry.id}/, response.body)
  end

  test "moving the entry to another metric moves its chart point" do
    modal_patch(@entry, value: "12", metric_id: @metric2.id)
    assert_equal @metric2.id, @entry.reload.metric_id
    assert_match(/thePoint.remove\(\)/, response.body)
  end

  test "an invalid value shows errors in the modal and saves nothing" do
    modal_patch(@entry, value: "-5")
    assert_response :success
    assert_equal 1503, @entry.reload.value
    assert_match(/modal-error-messages-container/, response.body)
    assert_no_match(/replaceWith/, response.body)
  end

  test "cannot move an entry to another user's metric" do
    theirs = FactoryBot.create(:metric, duser_id: @other.id)
    modal_patch(@entry, metric_id: theirs.id)
    assert_equal @metric.id, @entry.reload.metric_id
    assert_match(/is not one of your metrics/, response.body)
  end

  test "cannot edit another user's entry" do
    their_metric = FactoryBot.create(:metric, duser_id: @other.id)
    theirs = DuserMetric.create!(duser_id: @other.id, metric: their_metric, value: 5, occur_dttm: 1.day.ago)
    modal_patch(theirs, value: "42")
    assert_response :not_found
    assert_equal 5, theirs.reload.value
  end
end
