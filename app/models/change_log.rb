# What the change log needs to know that a row's own columns can't say: why it is changing and which other
# collection is involved. Reset after every request and job, so everything one of them writes shares a
# batch_id and reads as one entry in the log.
class ChangeLog < ActiveSupport::CurrentAttributes
  attribute :batch_id, :reason, :related

  def batch_id
    super || (self.batch_id = SecureRandom.uuid)
  end

  # batch_id is only for work split over several jobs, which would otherwise log an entry each
  def self.track(reason:, related: nil, batch_id: nil, &)
    set({ reason:, related:, batch_id: batch_id || self.batch_id }, &)
  end
end
