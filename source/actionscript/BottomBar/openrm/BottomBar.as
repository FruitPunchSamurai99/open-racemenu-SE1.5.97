// OpenRaceMenu's private SkyUI BottomBar wrapper. The original ButtonPanel,
// MappedButton and keyboard/controller artwork are retained in the library.
// Inventory player stats, barter, crafting and meters have no consumer here.
class openrm.BottomBar extends MovieClip
{
    var buttonPanel;
    function BottomBar() { super(); }
    function positionElements(leftOffset, rightOffset)
    {
        this.buttonPanel._x=leftOffset;
        this.buttonPanel.updateButtons(true);
    }
    function setPlatform(platform, ps3)
    {
        this.buttonPanel.setPlatform(platform, ps3);
    }
}
