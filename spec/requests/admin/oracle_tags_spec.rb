require 'rails_helper'

# Only the toggle is covered: the index renders a full page, which CI cannot (no built tailwind.css)
RSpec.describe 'Admin oracle tags', type: :request do
  let(:tag) { create(:oracle_tag, slug: 'mana-rock', label: 'mana rock') }

  def sign_in(user)
    post login_path, params: { email: user.email, password: 'password123' }
  end

  it 'lets an admin hide and show a tag' do
    sign_in(create(:user, role: '9001'))

    patch admin_oracle_tag_path(tag), params: { disabled: 'true' }
    expect(response).to redirect_to(admin_oracle_tags_path)
    expect(tag.reload).to be_disabled

    patch admin_oracle_tag_path(tag), params: { disabled: 'false' }
    expect(tag.reload).not_to be_disabled
  end

  it 'does not touch user tags, which are private' do
    user_tag = create(:oracle_tag, :user_created)
    sign_in(create(:user, role: '9001'))

    patch admin_oracle_tag_path(user_tag), params: { disabled: 'true' }

    expect(response).to have_http_status(:not_found)
    expect(user_tag.reload).not_to be_disabled
  end

  it 'refuses anyone else' do
    sign_in(create(:user))

    patch admin_oracle_tag_path(tag), params: { disabled: 'true' }

    expect(response).to redirect_to(root_path)
    expect(tag.reload).not_to be_disabled
  end
end
