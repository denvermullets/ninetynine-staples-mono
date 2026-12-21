require 'rails_helper'

# Only the modal partial and streams render here, never a layout: CI has no built tailwind.css.
RSpec.describe 'Collection merges', type: :request do
  let(:user) { create(:user) }
  let!(:binder) { create(:collection, user: user, name: 'Trade Binder') }
  let!(:shoebox) { create(:collection, user: user, name: 'Shoebox') }
  let!(:deck) { create(:collection, user: user, name: 'Goblin Deck', collection_type: 'commander_deck') }

  def log_in(as)
    post login_path, params: { email: as.email, password: 'password123' }
  end

  def merge(collection, other, keep)
    post collection_merge_path(collection), params: { other_collection_id: other.id, keep: keep }, as: :turbo_stream
  end

  it 'offers the other collections but not decks' do
    log_in(user)

    get new_collection_merge_path(binder)

    expect(response.body).to include('id="collection_modal"', 'Trade Binder', 'Shoebox')
    expect(response.body).not_to include('Goblin Deck')
  end

  it 'explains itself when there is nothing to merge with' do
    shoebox.destroy!
    log_in(user)

    get new_collection_merge_path(binder)

    expect(response.body).to include('You need another collection')
  end

  it 'absorbs the picked collection when this one stays' do
    log_in(user)

    expect { merge(binder, shoebox, 'this') }
      .to have_enqueued_job(MergeCollectionsJob).with(binder.id, shoebox.id, user.id)
    expect(response.body).to include('action="remove"', %(target="collection_card_#{shoebox.id}"))
  end

  it 'absorbs this one when the picked collection stays' do
    log_in(user)

    expect { merge(binder, shoebox, 'other') }
      .to have_enqueued_job(MergeCollectionsJob).with(shoebox.id, binder.id, user.id)
    expect(response.body).to include(%(target="collection_card_#{binder.id}"))
  end

  it "refuses decks, itself and somebody else's collection" do
    log_in(user)
    strangers = create(:collection, user: create(:user))

    [deck, binder, strangers].each do |other|
      expect { merge(binder, other, 'this') }.not_to have_enqueued_job(MergeCollectionsJob)
      expect(response).to have_http_status(:not_found)
    end
  end
end
