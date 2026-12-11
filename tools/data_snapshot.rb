# Usage (Docker): docker compose -f docker/compose.yml cp tools/data_snapshot.rb web:/tmp/s.rb
#   docker compose -f docker/compose.yml exec -T web bin/rails runner /tmp/s.rb > before.json
# Host: bin/rails runner tools/data_snapshot.rb > before.json  (needs Rserve for reviews)
# Compare two outputs for equality before/after a migration (docs/planning/dev-docker-sync.md Phase 2).
# Chart series for every metric with entries, and StatSample inputs for every review.
require "rserve"
out = { "entries" => DuserMetric.count, "value_sum" => DuserMetric.sum(:value).to_s }
out["series"] = DuserMetric.distinct.pluck(:metric_id, :duser_id).map do |mid, duser|
  ["#{mid}/#{duser}", HSSeries.new(Metric.find(mid), duser).write[:data]]
end.to_h
conn = Rserve::Connection.new
out["reviews"] = Review.all.map do |r|
  begin
    s = StatSample.new(r, conn)
    [r.id, { "ds" => s.ds, "x" => s.x_values, "y" => s.y_values, "messages" => s.messages }]
  rescue => e
    [r.id, { "error" => "#{e.class}: #{e.message[0, 120]}" }]
  end
end.to_h
conn.close
puts out.to_json
