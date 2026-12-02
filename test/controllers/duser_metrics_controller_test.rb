require 'test_helper'
#minitest-hooks gem allows the before/after methods
require 'minitest/hooks'

class ActiveSupport::TestCase
  extend Minitest::Spec::DSL
end

class ActionDispatch::IntegrationTest
  extend Minitest::Spec::DSL
end

#Minitest.after_run { MetricsControllerTest.after_run }
class DuserMetricsControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers 
  include Minitest::Hooks 
  before(:all) do
    @duser = FactoryBot.create(:duser)
    @duser2 = FactoryBot.create(:duser)
    @m = FactoryBot.create(:metric , duser_id: @duser.id)
    @m_2 = FactoryBot.create(:metric , duser_id: @duser2.id)
    puts "Created 2 Dusers and 2 Metrics"
  end
  setup do
    sign_in @duser
  end

  after(:all) do
    TestSupport.clean_database!
    puts "Executed after(all) cleanup"
  end

 test "should get index of only the users own and system-owned metrics" do
   authrecs = []
   unauthrecs = []
   #
   # create a set of 3 new duser_metrics for each duser, including the system_user, storing resulting duser_Metric
   # object in an array of authorized and unauthorized records.  The objects created for duser2
   # the signed-in duser should not be able to see.
   #
    authrecs.concat(FactoryBot.create_list(:duser_metric,3 , duser_id: @duser.id, metric_id: @m.id))
    unauthrecs.concat(FactoryBot.create_list(:duser_metric,3 , duser_id: @duser2.id, metric_id: @m_2.id))
    puts "authrecs: #{authrecs.length}"
    puts "unauthrecs: #{unauthrecs.length}"
    #
    # call the MetricsController#index action
    #
    get duser_metrics_path 
    assert_response :success
    #
    #the ids in the returned duser_metrics should match the ids in the authorized duser_metrics
    assert (assigns(:duser_metrics).map(&:id) - authrecs.map(&:id)).length == 0
    #
    # the ids in the returned duser_metrics should contain none of the ids from the unauthorized duser_metrics
    assert (assigns(:duser_metrics).map(&:id) - unauthrecs.map(&:id)) == assigns(:duser_metrics).map(&:id) 
    assert_equal 6, DuserMetric.count
  end

 test "should should allow only numeric value for metric or event" do
   @duser_metric = FactoryBot.create(:duser_metric, duser_id: @duser.id, metric_id: @m.id)
   original_value = @duser_metric.value
   # The table form posts duser_metrics[<id>][value]; see shared/_duser_metric_tr
   patch duser_metric_path(@duser_metric),
         params: { duser_metrics: { @duser_metric.id.to_s => { value: 'imastring' } } }
   # The non-numeric value must not be saved
   assert_equal original_value, @duser_metric.reload.value
   # and the model reports why
   @duser_metric.value = 'imastring'
   assert_not @duser_metric.valid?
   assert_equal ["is not a number"], @duser_metric.errors[:value]
  end

 test "should update a value from the table row form" do
   dm = FactoryBot.create(:duser_metric, duser_id: @duser.id, metric_id: @m.id, value: 5)
   patch duser_metric_path(dm), params: { duser_metrics: { dm.id.to_s => { value: 42 } } }, xhr: true
   assert_equal 42, dm.reload.value
 end

 test "should not update another duser's value from the table row form" do
   other = FactoryBot.create(:duser_metric, duser_id: @duser2.id, metric_id: @m_2.id, value: 5)
   patch duser_metric_path(other), params: { duser_metrics: { other.id.to_s => { value: 42 } } }, xhr: true
   assert_response :not_found
   assert_equal 5, other.reload.value
 end
end
=begin
=end
