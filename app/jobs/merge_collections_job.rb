class MergeCollectionsJob < ApplicationJob
  queue_as :collection_updates

  def perform(kept_id, absorbed_id, user_id)
    user = User.find_by(id: user_id)
    return unless user

    result = Collections::Merge.call(kept_id: kept_id, absorbed_id: absorbed_id, user: user)
    return broadcast_toast(user, result[:error], 'error') unless result[:success]

    redraw_card(user, result[:kept])
    broadcast_toast(user, "\"#{result[:absorbed_name]}\" has been merged into \"#{result[:kept].name}\"", 'success')
  end

  private

  # the overview is likely still open, showing the count and value from before the merge
  def redraw_card(user, collection)
    Turbo::StreamsChannel.broadcast_replace_to(
      "user_#{user.id}_notifications",
      target: "collection_card_#{collection.id}",
      html: ApplicationController.render(
        partial: 'collections/overview_card',
        locals: { collection: collection, username: user.username, is_owner: true }
      )
    )
  end

  def broadcast_toast(user, message, type)
    Turbo::StreamsChannel.broadcast_append_to(
      "user_#{user.id}_notifications",
      target: 'toasts',
      html: ApplicationController.render(partial: 'shared/broadcast_toast', locals: { message: message, type: type })
    )
  end
end
